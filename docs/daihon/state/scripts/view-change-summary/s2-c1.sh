#!/usr/bin/env bash
# daihon-check: view-change-summary/s2-c1
# def-hash: sha256:a5e525b70ff3344585cc73c446a91bcb00a67f91a341071aae81ecc5bb018fb9
# session-start に「## 変更の要約」の 1 行だけを書き足しても、どのシナリオの
# stale_checks も rehearsal も変わらず、daihon diff は変更なし、
# daihon validate はエラー 0 件・警告 2 件（見本のままと同じ）かを確かめる。
set -u

export PATH="${HOME}/Gekidan/.tools/bin:${HOME}/.cargo/bin:${PATH}"
src="${HOME}/Gekidan/Daihon/examples/v2"
command -v daihon >/dev/null 2>&1 || { echo "daihon がない"; exit 77; }
command -v git >/dev/null 2>&1 || { echo "git がない"; exit 77; }
command -v jq >/dev/null 2>&1 || { echo "jq がない"; exit 77; }
[ -d "${src}" ] || { echo "見本 ${src} がない"; exit 77; }

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT
w="${d}/try-summary-hash"
cp -R "${src}" "${w}" || exit 1
cd "${w}" || exit 1

git init -q && git add -A \
  && git -c user.name=kantoku -c user.email=kantoku@example.invalid commit -qm base \
  || { echo "git の準備に失敗"; exit 1; }

# 見本のままの形式チェック（比べる相手）
base_val="$(daihon validate 2>&1)"
daihon status --json > s0.json || { echo "daihon status (s0) が失敗"; exit 1; }
printf '\n## 変更の要約\n- 2026-12-04: 一覧の並びの確認を足した\n' >> daihon/scenarios/session-start.md || exit 1
daihon status --json > s1.json || { echo "daihon status (s1) が失敗"; exit 1; }
diff_out="$(daihon diff --since HEAD 2>&1)"; diff_rc=$?
val_out="$(daihon validate 2>&1)"; val_rc=$?

fail=0

# --- stale_checks と rehearsal: どのシナリオも同じ ---
pick='[.scenarios[] | {id, has_s: has("stale_checks"), has_r: has("rehearsal"), stale_checks, rehearsal}]'
a="$(jq -S -c "${pick}" s0.json)" || { echo "NG: s0.json を読めない"; exit 1; }
b="$(jq -S -c "${pick}" s1.json)" || { echo "NG: s1.json を読めない"; exit 1; }
n="$(jq '.scenarios | length' s0.json)"
if [ "${n}" -eq 0 ]; then
  echo "NG: s0.json にシナリオがない"; fail=1
fi
if jq -e '[.scenarios[] | (has("stale_checks") and has("rehearsal"))] | all' s0.json >/dev/null \
   && jq -e '[.scenarios[] | (has("stale_checks") and has("rehearsal"))] | all' s1.json >/dev/null; then
  :
else
  echo "NG: stale_checks か rehearsal のないシナリオがある"; fail=1
fi
if [ "${a}" = "${b}" ]; then
  echo "OK: ${n} 個のシナリオで stale_checks と rehearsal が同じ"
else
  echo "NG: stale_checks か rehearsal が変わった"
  echo "s0: ${a}"
  echo "s1: ${b}"
  fail=1
fi

# --- daihon diff: 変更なし ---
echo "daihon diff: ${diff_out}"
if [ "${diff_rc}" -eq 0 ] && printf '%s\n' "${diff_out}" | grep -q '変更なし'; then
  echo "OK: daihon diff は変更なし"
else
  echo "NG: daihon diff が変更なしと出ない（終了コード ${diff_rc}）"; fail=1
fi

# --- daihon validate: エラー 0 件・警告 2 件（見本のままと同じ） ---
echo "daihon validate: ${val_out}"
if printf '%s\n' "${val_out}" | grep -q 'エラー 0 件、警告 2 件'; then
  echo "OK: daihon validate はエラー 0 件・警告 2 件"
else
  echo "NG: daihon validate がエラー 0 件・警告 2 件でない（終了コード ${val_rc}）"; fail=1
fi
if printf '%s\n' "${base_val}" | grep -q 'エラー 0 件、警告 2 件'; then
  echo "OK: 見本のままでもエラー 0 件・警告 2 件"
else
  echo "NG: 見本のままの形式チェックがエラー 0 件・警告 2 件でない: ${base_val}"; fail=1
fi

exit "${fail}"
