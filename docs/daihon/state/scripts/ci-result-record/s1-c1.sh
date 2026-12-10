#!/usr/bin/env bash
# daihon-check: ci-result-record/s1-c1
# def-hash: sha256:ba216d105ee1faa3a7ef9a8256fd887e1b1a64448f74fc447c32537f84d91f1d
# CI の run の記録を残し、読める（daihon ci record / ci list / validate）

if [ -n "${GEKIDAN_INSIDE_RUN:-}" ]; then
  echo "GEKIDAN_INSIDE_RUN があるので、この環境では確かめられない" >&2
  exit 77
fi
if ! command -v jq >/dev/null 2>&1; then
  echo "jq が無いので、この環境では確かめられない" >&2
  exit 77
fi

ROOT="$(pwd)"
D="$(mktemp -d)"
trap 'rm -rf "${D}"' EXIT

cp -R "${ROOT}/Daihon/examples/v2" "${D}/app" && cd "${D}/app" && git init -q && git add -A \
  && git -c user.name=t -c user.email=t@example.invalid commit -qm base || { echo "NG: 準備 C に失敗した"; exit 1; }
export PATH="${ROOT}/.tools/bin:${PATH}"

fail=0
ng() { echo "NG: $*"; fail=1; }

U=https://github.com/example/sample-cli/actions/runs
DAIHON_AGENT=ci-test daihon ci record --run "${U}/1001" --workflow ci.yml --commit 0123456789abcdef0123456789abcdef01234567 --conclusion success --tests 96,0 >"${D}/r1.txt" 2>&1
c1=$?
DAIHON_AGENT=ci-test daihon ci record --run "${U}/1002" --workflow ci.yml --commit 89abcdef0123456789abcdef0123456789abcdef --conclusion failure --tests 95,1 >"${D}/r2.txt" 2>&1
c2=$?
DAIHON_AGENT=ci-test daihon ci record --run "${U}/1003" --workflow quick-start.yml --commit 0123456 --conclusion success >"${D}/r3.txt" 2>&1
c3=$?
[ "${c1}" -eq 0 ] || ng "1 つめの ci record の終了コードが ${c1}: $(head -n 1 "${D}/r1.txt")"
[ "${c2}" -eq 0 ] || ng "2 つめの ci record の終了コードが ${c2}: $(head -n 1 "${D}/r2.txt")"
[ "${c3}" -eq 0 ] || ng "3 つめの ci record の終了コードが ${c3}: $(head -n 1 "${D}/r3.txt")"

DAIHON_AGENT=ci-test daihon ci list --all --json >"${D}/all.json" 2>"${D}/all.err"
DAIHON_AGENT=ci-test daihon ci list --json >"${D}/latest.json" 2>"${D}/latest.err"
DAIHON_AGENT=ci-test daihon ci list >"${D}/list.txt" 2>&1
DAIHON_AGENT=ci-test daihon validate >"${D}/val.txt" 2>&1

# --all --json
if jq -e 'type == "array"' "${D}/all.json" >/dev/null 2>&1; then
  n=$(jq 'length' "${D}/all.json")
  [ "${n}" = 3 ] || ng "ci list --all --json が 3 件でない（${n} 件）"
  jq -e 'all(.[]; .repo == "example/sample-cli")' "${D}/all.json" >/dev/null || ng "--all --json に repo が example/sample-cli でない記録がある"
  jq -e 'all(.[]; .by == "ci")' "${D}/all.json" >/dev/null || ng "--all --json に by が ci でない記録がある"
  jq -e 'all(.[]; .actor == "ci-test")' "${D}/all.json" >/dev/null || ng "--all --json に actor が ci-test でない記録がある"
  jq -e 'all(.[]; .run_checked == false)' "${D}/all.json" >/dev/null || ng "--all --json に run_checked が false でない記録がある"
  t1=$(jq -c '.[0].tests' "${D}/all.json")
  jq -e '.[0].tests | (type == "object" and (.passed // .pass) == 96 and (.failed // .fail) == 0) or (type == "array" and .[0] == 96 and .[1] == 0)' "${D}/all.json" >/dev/null 2>&1 \
    || ng "--all --json の 1 件めの tests が通過 96・失敗 0 でない（${t1}）"
  jq -e '.[2].tests == null' "${D}/all.json" >/dev/null || ng "--all --json の 3 件めに tests がある"
else
  ng "ci list --all --json が配列を出さない: $(head -n 1 "${D}/all.err")"
fi

# --json（組ごとの最新）
if jq -e 'type == "array"' "${D}/latest.json" >/dev/null 2>&1; then
  n=$(jq 'length' "${D}/latest.json")
  [ "${n}" = 2 ] || ng "ci list --json が 2 件でない（${n} 件）"
  jq -e '[.[] | select(.workflow == "ci.yml")] | length == 1 and (.[0].run_url | endswith("runs/1002"))' "${D}/latest.json" >/dev/null \
    || ng "ci list --json の ci.yml が runs/1002 の記録でない"
  jq -e '[.[] | select(.workflow == "quick-start.yml")] | length == 1 and (.[0].run_url | endswith("runs/1003"))' "${D}/latest.json" >/dev/null \
    || ng "ci list --json の quick-start.yml が runs/1003 の記録でない"
else
  ng "ci list --json が配列を出さない: $(head -n 1 "${D}/latest.err")"
fi

# 人が読む出力
l2=$(grep -F 'runs/1002' "${D}/list.txt")
l3=$(grep -F 'runs/1003' "${D}/list.txt")
if [ -z "${l2}" ]; then
  ng "ci list の出力に runs/1002 の行が無い: $(head -n 1 "${D}/list.txt")"
else
  case "${l2}" in *"CI の記録"*) ;; *) ng "ci list の runs/1002 の行に「CI の記録」が無い" ;; esac
  case "${l2}" in *"道具は run を確かめていない"*) ;; *) ng "ci list の runs/1002 の行に「道具は run を確かめていない」が無い" ;; esac
  case "${l2}" in *89abcde*) ;; *) ng "ci list の runs/1002 の行に 89abcde が無い" ;; esac
fi
if [ -z "${l3}" ]; then
  ng "ci list の出力に runs/1003 の行が無い"
else
  case "${l3}" in *"CI の記録"*) ;; *) ng "ci list の runs/1003 の行に「CI の記録」が無い" ;; esac
  case "${l3}" in *"道具は run を確かめていない"*) ;; *) ng "ci list の runs/1003 の行に「道具は run を確かめていない」が無い" ;; esac
  case "${l3}" in *"テストの数は読んでいない"*) ;; *) ng "ci list の runs/1003 の行に「テストの数は読んでいない」が無い" ;; esac
fi

# validate
grep -q 'エラー 0 件' "${D}/val.txt" || ng "daihon validate のエラーが 0 件でない: $(tail -n 1 "${D}/val.txt")"
if grep -q 'V2-LAYOUT-UNKNOWN' "${D}/val.txt"; then
  ng "daihon validate に V2-LAYOUT-UNKNOWN の行がある"
fi

exit "${fail}"
