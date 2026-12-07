#!/usr/bin/env bash
# daihon-check: inside-run-mark/s1-c1
# def-hash: sha256:ef47e58708426389ac1b7ee764af5b66f031b4bc741f4b24693beab7bc90821c
# 中から呼ばれた印 GEKIDAN_INSIDE_RUN が、修正ループの開発役に付くかを確かめる。

if [ -n "${GEKIDAN_INSIDE_RUN:-}" ]; then
  echo "GEKIDAN_INSIDE_RUN が空でない（${GEKIDAN_INSIDE_RUN}）ので、この環境では確かめられない"
  exit 77
fi

ROOT="$(pwd)"
if [ -x "${ROOT}/.tools/bin/kantoku" ]; then
  KANTOKU="${ROOT}/.tools/bin/kantoku"
elif command -v kantoku >/dev/null 2>&1; then
  KANTOKU="$(command -v kantoku)"
else
  echo "kantoku が見つからないので、この環境では確かめられない"
  exit 77
fi
if [ ! -d "${ROOT}/Daihon/examples/v2" ]; then
  echo "Daihon/examples/v2 が無いので、この環境では確かめられない"
  exit 77
fi

D="$(mktemp -d)"
trap 'rm -rf "${D}"' EXIT

cat > "${D}/env.sh" <<SH
#!/bin/sh
echo "inside=\${GEKIDAN_INSIDE_RUN} agent=\${DAIHON_AGENT}" >> "${D}/env.txt"
touch fixed.txt
echo "KANTOKU_SUMMARY: fixed.txt を足した"
SH

for w in w1 w2; do
  cp -R "${ROOT}/Daihon/examples/v2" "${D}/${w}" || { echo "NG: 見本を ${w} に写せない"; exit 1; }
  ( cd "${D}/${w}" && git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base ) >/dev/null 2>&1 \
    || { echo "NG: ${w} で git の準備ができない"; exit 1; }
done

( cd "${D}/w1" && SAMPLE_CLI_FULL=1 PATH="${ROOT}/Daihon/examples/sample-project:${PATH}" \
    "${KANTOKU}" fix --scenario session-handoff --yes --no-model --max-retries 1 --worker "cmd:sh ${D}/env.sh" ) > "${D}/w1.log" 2>&1
echo "w1: kantoku fix exit=$?"
( cd "${D}/w2" && GEKIDAN_INSIDE_RUN=outer-x SAMPLE_CLI_FULL=1 PATH="${ROOT}/Daihon/examples/sample-project:${PATH}" \
    "${KANTOKU}" fix --scenario session-handoff --yes --no-model --max-retries 1 --worker "cmd:sh ${D}/env.sh" ) > "${D}/w2.log" 2>&1
echo "w2: kantoku fix exit=$?"

if [ ! -f "${D}/env.txt" ]; then
  echo "--- w1.log (末尾)"; tail -n 20 "${D}/w1.log"
  echo "NG: 偽の開発役が呼ばれず、env.txt が無い"
  exit 1
fi
echo "--- env.txt"
cat "${D}/env.txt"

n="$(wc -l < "${D}/env.txt" | tr -d ' ')"
if [ "${n}" != "2" ]; then
  echo "NG: env.txt が 2 行でない（${n} 行）"
  exit 1
fi
l1="$(sed -n 1p "${D}/env.txt")"
l2="$(sed -n 2p "${D}/env.txt")"
fail=0
case "${l1}" in
  *inside=kantoku-fix*) ;;
  *) echo "NG: 1 行目に inside=kantoku-fix が無い（${l1}）"; fail=1 ;;
esac
case "${l2}" in
  *inside=outer-x*) ;;
  *) echo "NG: 2 行目に inside=outer-x が無い（${l2}）"; fail=1 ;;
esac
for i in 1 2; do
  line="$(sed -n "${i}p" "${D}/env.txt")"
  val="${line##*agent=}"
  if [ "${val}" = "${line}" ] || [ -z "${val}" ]; then
    echo "NG: ${i} 行目の agent= のあとが空（${line}）"
    fail=1
  fi
done
[ "${fail}" -eq 0 ] || exit 1
echo "OK: 1 行目 inside=kantoku-fix、2 行目 inside=outer-x、どちらも agent= が空でない"
exit 0
