#!/usr/bin/env bash
# daihon-check: ci-result-record/s3-c1
# def-hash: sha256:40d244288774399f26272b0f0a499ff7514e3d442925726b78310baa7ce1aaa2
# daihon status とページで、CI の記録が「道具は run を確かめていない」と run の URL・commit つきで出て、人の記録の言葉で出ないことを確かめる。

if [ -n "${GEKIDAN_INSIDE_RUN:-}" ]; then
  echo "GEKIDAN_INSIDE_RUN が付いているので、この環境では確かめられない" >&2
  exit 77
fi

ROOT="$(pwd)"
D="$(mktemp -d)"
trap 'rm -rf "${D}"' EXIT

# 準備 C
cp -R "${ROOT}/Daihon/examples/v2" "${D}/app" || { echo "NG: 見本を写せない"; exit 1; }
cd "${D}/app" || { echo "NG: 写した見本に移れない"; exit 1; }
git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base || { echo "NG: git の準備に失敗"; exit 1; }
export PATH="${ROOT}/.tools/bin:${PATH}"

fail=0
ng() { echo "NG: $*"; fail=1; }

DAIHON_AGENT=ci-test daihon check spike notify-permission --go --reason "CI の run で確かめた" \
  --ci-run https://github.com/example/sample-cli/actions/runs/1001 \
  --commit 0123456789abcdef0123456789abcdef01234567 --tests 96,0 > "${D}/out1.txt" 2>&1
c1=$?
echo "notify-permission の記録: 終了コード ${c1}"
DAIHON_AGENT=ci-test daihon ci record --run https://github.com/example/sample-cli/actions/runs/1003 \
  --workflow quick-start.yml --commit 0123456 --conclusion success > "${D}/out2.txt" 2>&1
c2=$?
echo "runs/1003 の記録: 終了コード ${c2}"

daihon status > "${D}/status.txt" 2> "${D}/status.err"
daihon view --out "${D}/view.html" > "${D}/view.out" 2>&1 && sed -e 's/<[^>]*>/ /g' "${D}/view.html" > "${D}/view.txt"
[ -f "${D}/view.txt" ] || : > "${D}/view.txt"

hint=""
[ "${c1}" -ne 0 ] && hint="${hint}（notify-permission の記録が終了コード ${c1}: $(head -n 1 "${D}/out1.txt")）"
[ "${c2}" -ne 0 ] && hint="${hint}（runs/1003 の記録が終了コード ${c2}: $(head -n 1 "${D}/out2.txt")）"

for name in status view; do
  f="${D}/${name}.txt"
  for w in "CI の記録" "道具は run を確かめていない" "https://github.com/example/sample-cli/actions/runs/1001" "0123456"; do
    grep -qF -- "${w}" "${f}" || ng "${name}.txt に「${w}」が無い${hint}"
  done
  if grep -qF -- "runs/1003" "${f}"; then
    ok="$(awk -v key="runs/1003" -v want="テストの数は読んでいない" '
      { if (prev_hit && index($0, want) > 0) found = 1
        hit = (index($0, key) > 0)
        if (hit && index($0, want) > 0) found = 1
        prev_hit = hit }
      END { print (found ? "yes" : "no") }' "${f}")"
    [ "${ok}" = "yes" ] || ng "${name}.txt の runs/1003 を含む行とその次の行に「テストの数は読んでいない」が無い"
  else
    ng "${name}.txt に runs/1003 が無い${hint}"
  fi
  if grep -F -- "notify-permission" "${f}" | grep -qF -- "人の記録"; then
    ng "${name}.txt の notify-permission を含む行に「人の記録」がある"
  fi
  if grep -F -- "notify-permission" "${f}" | grep -qF -- "人が確かめた"; then
    ng "${name}.txt の notify-permission を含む行に「人が確かめた」がある"
  fi
done

exit "${fail}"
