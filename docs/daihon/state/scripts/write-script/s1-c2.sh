#!/usr/bin/env bash
# daihon-check: write-script/s1-c2
# def-hash: sha256:b0e68366ec8e8d93b33d75ad33a20a9ce295a9203522697e8ad6d06256df92d8
# 台本のない新しいリポジトリで、雛形だけ作る偽の Sakka を `sakka write` で動かし、締めの出力とできたファイルを確かめる。
set -u

if [ -d "${HOME}/Gekidan/.tools/bin" ]; then
  PATH="${HOME}/Gekidan/.tools/bin:${HOME}/.cargo/bin:${PATH}"
fi
for t in sakka daihon git; do
  if ! command -v "${t}" >/dev/null 2>&1; then
    echo "${t} が見つからないため、この環境では実行できません"
    exit 77
  fi
done

if [ -d "${HOME}/Gekidan/.tmp" ]; then
  d="$(mktemp -d "${HOME}/Gekidan/.tmp/verify-write-s1c2.XXXXXX")"
else
  d="$(mktemp -d)"
fi
trap 'rm -rf "${d}"' EXIT

# sakka が締めで commit するため、git の名義が無い環境でも動くように仮の名義を渡す
export GIT_AUTHOR_NAME="verify" GIT_AUTHOR_EMAIL="verify@example.invalid"
export GIT_COMMITTER_NAME="verify" GIT_COMMITTER_EMAIL="verify@example.invalid"

cd "${d}" || { echo "NG: 一時フォルダに移れない"; exit 1; }
git init -q || { echo "NG: git init に失敗した"; exit 1; }

out="${d}.out"
trap 'rm -rf "${d}" "${out}"' EXIT
SAKKA_AGENT_CMD="sh -c 'daihon init --v2 --project demo --title demo'" sakka write --root . >"${out}" 2>&1
code=$?
cat "${out}"

fail=0
ng() { echo "NG: $1"; fail=1; }

[ "${code}" -eq 0 ] || ng "sakka write の終了コードが 0 でない（${code}）"

close_line="$(grep -n -F -- '── Sakka の締め ──' "${out}" | head -n 1 | cut -d: -f1)"
if [ -z "${close_line}" ]; then
  ng "「── Sakka の締め ──」が出ない"
else
  # エージェント（daihon init）の出力より後に締めが出ていること
  agent_line="$(grep -n -E '作成しました|設定ファイルを作成' "${out}" | tail -n 1 | cut -d: -f1)"
  if [ -n "${agent_line}" ] && [ "${agent_line}" -gt "${close_line}" ]; then
    ng "締めがエージェントの出力より前に出ている"
  fi
  after="$(tail -n "+${close_line}" "${out}")"
  printf '%s\n' "${after}" | grep -q -F -- '形式チェック（v2）: エラー 0 件、警告 2 件' \
    || ng "締めに「形式チェック（v2）: エラー 0 件、警告 2 件」が出ない"
  printf '%s\n' "${after}" | grep -q -F -- 'V2-LIST-EMPTY' \
    || ng "締めに V2-LIST-EMPTY の警告が出ない"
  printf '%s\n' "${after}" | grep -q -F -- 'V2-CONTENT-TODO' \
    || ng "締めに V2-CONTENT-TODO の警告が出ない"
  printf '%s\n' "${after}" | grep -q -F -- '今回足した・変えたシナリオ: 変更なし' \
    || ng "締めに「今回足した・変えたシナリオ: 変更なし」が出ない"
fi

for f in .daihon.toml daihon/spec.md daihon/scenarios.md; do
  [ -f "${d}/${f}" ] || ng "${f} ができていない"
done

exit "${fail}"
