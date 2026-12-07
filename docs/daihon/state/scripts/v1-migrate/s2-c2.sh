#!/usr/bin/env bash
# daihon-check: v1-migrate/s2-c2
# def-hash: sha256:613dbb7e83ab04fbcd967cd077e0daa4284046b6ebadba6d161c254db8a26f8e
# v1 の見本（Daihon/examples/scenarios）を写した git リポジトリで s1-c1〜s2-c1 の手順を踏み、
# sakka write --root .（SAKKA_AGENT=claude）を走らせる。モデルは呼ばず、Claude の代わりに
# 区切りのないチェックをすべて「操作 → 期待」の形に書き直す決め打ちの役（SAKKA_AGENT_CMD）を使う。
# 締めに「形式チェック（v2）: エラー 0 件」と「~ rio-herdr-cross-machine: チェック変更 …」が出て、
# daihon status --json で v1 で通っていたチェック（s1-c1 など）が stale になり、legacy の記録が残ることを確かめる。
set -u
export PATH="${HOME}/Gekidan/.tools/bin:${HOME}/.cargo/bin:${PATH}"
root="$(pwd)"
examples="${root}/Daihon/examples"
[ -d "${examples}/scenarios" ] || examples="${HOME}/Gekidan/Daihon/examples"
if [ ! -d "${examples}/scenarios" ]; then
  echo "見本（Daihon/examples/scenarios）が見つからない"; exit 77
fi
for t in daihon sakka git jq perl grep; do
  command -v "${t}" >/dev/null 2>&1 || { echo "${t} が見つからない"; exit 77; }
done

d="$(mktemp -d)"; trap 'rm -rf "${d}"' EXIT
w="${d}/try-migrate"
mkdir "${w}" || { echo "NG: 一時フォルダを作れない"; exit 1; }
cp -R "${examples}/scenarios" "${w}/" || { echo "NG: 見本を写せない"; exit 1; }
cd "${w}" || exit 1
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.invalid GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.invalid
git init -q && git add -A && git commit -qm base || { echo "NG: git の準備に失敗"; exit 1; }

# s1-c1〜s2-c1 の手順（ここでは結果を確かめない）
daihon migrate --dry-run >/dev/null 2>&1
if ! daihon migrate >/dev/null 2>&1; then
  echo "NG: 前提の daihon migrate が失敗した"; exit 1
fi
daihon status >/dev/null 2>&1
daihon validate >/dev/null 2>&1
sakka prompt --root . >/dev/null 2>&1

# 書き直す前に、rio-herdr-cross-machine で v1 から引き継いで「通った」になっているチェックを集める
before="$(daihon status --json 2>/dev/null)"
passed_ids="$(printf '%s\n' "${before}" | jq -r '
  .scenarios[] | select(.id == "rio-herdr-cross-machine") | .steps[].checks[]
  | select(.record != null and .record.by == "legacy" and .record.state == "passed") | .id' 2>/dev/null)"
if [ -z "${passed_ids}" ]; then
  echo "NG: 前提として rio-herdr-cross-machine に v1 で通っていたチェックが無い"; exit 1
fi
echo "v1 で通っていたチェック: $(printf '%s ' ${passed_ids})"

# Claude の代わり: 区切りのないチェックの行を「<元の文> を確かめる → <元の文>」の形に書き直す
# （perl はバイト列で扱う。\xe2\x86\x92 は「→」、その前のバイト列は「を確かめる」）
cat > "${d}/fake-agent.sh" <<'EOF'
#!/bin/sh
for f in daihon/scenarios/*.md; do
  perl -i -pe 'if (/^(\s*- \[[^\]]+\] s\d+-c\d+: )(.*?)\s*$/) { my ($h, $t) = ($1, $2); if ($t !~ /\xe2\x86\x92/ && $t !~ / -> /) { $_ = "$h$t \xe3\x82\x92\xe7\xa2\xba\xe3\x81\x8b\xe3\x82\x81\xe3\x82\x8b \xe2\x86\x92 $t\n"; } }' "$f"
done
EOF

out="$(SAKKA_AGENT=claude SAKKA_AGENT_CMD="sh ${d}/fake-agent.sh {prompt_file}" sakka write --root . 2>&1)"
code=$?
echo "${out}"
echo "--- sakka write --root . の終了コード: ${code}"

ok=0
closing="$(printf '%s\n' "${out}" | awk 'f { print } /Sakka の締め/ { f = 1 }')"
[ -n "${closing}" ] || closing="${out}"
if ! printf '%s\n' "${closing}" | grep -qF '形式チェック（v2）: エラー 0 件'; then
  echo "NG: 締めに「形式チェック（v2）: エラー 0 件」が出ない"; ok=1
fi
if ! printf '%s\n' "${closing}" | grep -qE '^[[:space:]]*~ rio-herdr-cross-machine: チェック変更'; then
  echo "NG: 締めに「~ rio-herdr-cross-machine: チェック変更 …」が出ない"; ok=1
fi

after="$(daihon status --json 2>/dev/null)"
if [ -z "${after}" ]; then
  echo "NG: daihon status --json が何も出さない"; exit 1
fi
case " $(printf '%s ' ${passed_ids})" in
  *" s1-c1 "*) ;;
  *) echo "NG: s1-c1 が v1 で通っていたチェックに入っていない"; ok=1 ;;
esac
for id in ${passed_ids}; do
  st="$(printf '%s\n' "${after}" | jq -r --arg id "${id}" '
    .scenarios[] | select(.id == "rio-herdr-cross-machine") | .steps[].checks[] | select(.id == $id) | .status')"
  echo "${id}: status=${st}"
  if [ "${st}" != "stale" ]; then
    echo "NG: rio-herdr-cross-machine の ${id} が stale にならない（${st}）"; ok=1
  fi
  legacy="$(printf '%s\n' "${after}" | jq -r --arg id "${id}" '
    .scenarios[] | select(.id == "rio-herdr-cross-machine") | .steps[].checks[] | select(.id == $id)
    | ([.record] + (.history // [])) | map(select(. != null and .by == "legacy")) | length')"
  if [ "${legacy:-0}" -lt 1 ] 2>/dev/null || [ -z "${legacy}" ]; then
    echo "NG: rio-herdr-cross-machine の ${id} に前の legacy の記録が残っていない"; ok=1
  fi
done
exit "${ok}"
