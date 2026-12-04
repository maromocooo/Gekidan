#!/usr/bin/env bash
# daihon-check: quick-start-ci/s1-c2
# def-hash: sha256:05d3076fac1269444a702c297ae97893ba6287ccdd9e4117a931692e495b51ca
#
# origin/main の先頭の commit に対する、ubuntu-latest で走るワークフロー（s1-c1 のファイル）の
# push の run を、GitHub の公開の API（認証なし）で読み、conclusion が success で、
# Quick start を打つステップが success（skipped ではない）かを確かめる。
# 終了コード: 0 = 通った / 77 = この環境では実行できない / それ以外 = 落ちた
set -u

command -v git >/dev/null 2>&1 || { echo "git が無い"; exit 77; }
command -v curl >/dev/null 2>&1 || { echo "curl が無い"; exit 77; }
command -v jq >/dev/null 2>&1 || { echo "jq が無い"; exit 77; }

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

# --- origin の URL から GitHub の所有者とリポジトリの名前を取る ---
# 見張りの写し（snapshot）では origin が手元の Gekidan のフォルダを指すので、
# GitHub の URL になるまで、そのフォルダの origin をたどる（最大 5 段）。
url="$(git remote get-url origin 2>/dev/null)" || { echo "origin が無い"; exit 77; }
hop=0
while [ -n "${url}" ] && [ -d "${url}" ] && [ "${hop}" -lt 5 ]; do
  url="$(git -C "${url}" remote get-url origin 2>/dev/null)" || url=""
  hop=$((hop + 1))
done
slug="$(printf '%s\n' "${url}" | sed -nE 's#^(git@github\.com:|ssh://git@github\.com/|https://([^@/]*@)?github\.com/)([^/]+/[^/]+)$#\3#p' | sed -E 's#\.git$##; s#/$##')"
[ -n "${slug}" ] || { echo "origin が GitHub のリポジトリを指していない"; exit 77; }
echo "GitHub のリポジトリ: ${slug}"

# --- origin/main の先頭の commit ---
git fetch -q origin 2>/dev/null || echo "（git fetch に失敗。手元の origin/main で続ける）"
sha="$(git rev-parse origin/main 2>/dev/null)" || { echo "origin/main が無い"; exit 1; }
echo "origin/main の先頭: ${sha}"

# --- s1-c1 のファイル（ubuntu-latest で走るワークフロー） ---
wfs=""
for f in $(git ls-tree --name-only origin/main .github/workflows/ 2>/dev/null); do
  if git show "origin/main:${f}" 2>/dev/null | grep -q 'ubuntu-latest'; then
    wfs="${wfs} ${f}"
  fi
done
[ -n "${wfs}" ] || { echo "NG: origin/main に ubuntu-latest で走るワークフローが無い"; exit 1; }

api() { # $1 = API のパス, $2 = 書き出すファイル。HTTP の状態を出す
  curl -sS -o "$2" -w '%{http_code}' \
    -H 'Accept: application/vnd.github+json' \
    -H 'X-GitHub-Api-Version: 2022-11-28' \
    "https://api.github.com$1" 2>"${d}/curl.err"
}
check_http() { # $1 = 状態, $2 = 本文のファイル
  case "$1" in
    200) return 0 ;;
    000) echo "GitHub の API に届かない: $(cat "${d}/curl.err")"; exit 77 ;;
    403|429)
      if grep -qi 'rate limit' "$2"; then echo "GitHub の API の回数の上限（認証なし）に当たった"; exit 77; fi
      echo "NG: GitHub の API が $1 を返した"; cat "$2"; exit 1 ;;
    *) echo "NG: GitHub の API が $1 を返した"; head -c 500 "$2"; echo; exit 1 ;;
  esac
}

fail=0
for f in ${wfs}; do
  wf="$(basename "${f}")"
  echo "--- ${f} ---"
  code="$(api "/repos/${slug}/actions/workflows/${wf}/runs?head_sha=${sha}&event=push&per_page=100" "${d}/runs.json")"
  check_http "${code}" "${d}/runs.json"
  # その commit の push の run（新しいものから）
  jq -r --arg sha "${sha}" '.workflow_runs[] | select(.head_sha == $sha and .event == "push")
    | "\(.id)\t\(.status)\t\(.conclusion // "null")"' "${d}/runs.json" > "${d}/runs.tsv"
  if [ ! -s "${d}/runs.tsv" ]; then
    echo "NG: ${sha} に対する ${f} の push の run が無い"
    fail=1; continue
  fi
  ok_run=""
  while IFS="$(printf '\t')" read -r id st concl; do
    echo "run ${id}: status=${st} conclusion=${concl}"
    if [ "${concl}" = "success" ]; then ok_run="${id}"; break; fi
  done < "${d}/runs.tsv"
  if [ -z "${ok_run}" ]; then
    echo "NG: ${f} の push の run の conclusion が success ではない"
    fail=1; continue
  fi
  echo "OK: run ${ok_run} の conclusion が success"

  code="$(api "/repos/${slug}/actions/runs/${ok_run}/jobs?per_page=100" "${d}/jobs.json")"
  check_http "${code}" "${d}/jobs.json"
  # Quick start を打つステップ: 名前に「Quick start」と「打」が入るステップ
  jq -r '.jobs[] | .name as $j | .steps[]
    | select((.name | ascii_downcase | test("quick[ -]?start")) and (.name | test("打")))
    | "\($j)\t\(.name)\t\(.status)\t\(.conclusion // "null")"' "${d}/jobs.json" > "${d}/steps.tsv"
  if [ ! -s "${d}/steps.tsv" ]; then
    echo "NG: run ${ok_run} の job に Quick start を打つステップが無い"
    fail=1; continue
  fi
  while IFS="$(printf '\t')" read -r job step st concl; do
    if [ "${concl}" = "success" ]; then
      echo "OK: ステップ「${step}」（job: ${job}）が success"
    else
      echo "NG: ステップ「${step}」（job: ${job}）が ${concl}（status=${st}）"
      fail=1
    fi
  done < "${d}/steps.tsv"
done

if [ "${fail}" -eq 0 ]; then
  echo "通った: ${sha} の push の run が success で、Quick start を打つステップも success"
fi
exit "${fail}"
