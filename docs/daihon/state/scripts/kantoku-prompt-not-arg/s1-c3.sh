#!/usr/bin/env bash
# daihon-check: kantoku-prompt-not-arg/s1-c3
# def-hash: sha256:dd565626147f235bcbe646aa75818b5c515649d84164c7cbe8a82e3236f51759
# 偽の claude が標準入力の頭の 10 バイトだけ読んで終わっても、kantoku fix が 60 秒のうちに終わることを確かめる。
set -u

ROOT="$(pwd)"
for tool in git awk; do
  if ! command -v "${tool}" >/dev/null 2>&1; then
    echo "${tool} が見つからないので確かめられない" >&2
    exit 77
  fi
done

T="$(mktemp -d)"
pid=""
cleanup() {
  if [ -n "${pid}" ] && kill -0 "${pid}" 2>/dev/null; then
    kill "${pid}" 2>/dev/null
    wait "${pid}" 2>/dev/null
  fi
  rm -rf "${T}"
}
trap cleanup EXIT

export KANTOKU_STATE_DIR="${T}/s" KANTOKU_DB_PATH="${T}/k.db" KANTOKU_STRONG_MODEL=none
export PATH="${T}/bin:${ROOT}/Daihon/examples/sample-project:${ROOT}/.tools/bin:${PATH}"

if ! command -v kantoku >/dev/null 2>&1; then
  echo "kantoku が見つからないので確かめられない" >&2
  exit 77
fi

# 見本を写し、session-handoff の要件の最後に pad-0001..pad-3000 を足す
w="${T}/w-claude"
cp -R "${ROOT}/Daihon/examples/v2" "${w}" || { echo "NG: 見本を写せない"; exit 1; }
sc="${w}/daihon/scenarios/session-handoff.md"
awk '
  /^## / { insec = ($0 == "## 要件") }
  { lines[NR] = $0; if (insec && $0 ~ /^- /) last = NR }
  END {
    for (i = 1; i <= NR; i++) {
      print lines[i]
      if (i == last) {
        for (k = 1; k <= 3000; k++) printf "- pad-%04d: ふくらませるための要件 %04d\n", k, k
      }
    }
  }
' "${sc}" > "${T}/sc.md" && mv "${T}/sc.md" "${sc}"
if ! grep -q 'pad-3000' "${sc}"; then
  echo "NG: 準備で要件を足せなかった"
  exit 1
fi
(cd "${w}" && git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base) \
  || { echo "NG: 写しで git commit できない"; exit 1; }

# 偽の claude（標準入力の頭 10 バイトだけ読んで 0 で終わる）
mkdir -p "${T}/bin"
cat > "${T}/bin/claude" <<EOF
#!/bin/sh
if [ "\$1" = "--version" ]; then
  echo "0.0.0 (fake)"
  exit 0
fi
echo call >> "${T}/calls-claude"
head -c 10 > "${T}/head-claude"
exit 0
EOF
chmod +x "${T}/bin/claude"

(cd "${w}" && exec kantoku fix --scenario session-handoff --yes --no-model --max-retries 1 --worker claude --json < /dev/null > "${T}/out-head.json" 2> "${T}/err-head.txt") &
pid=$!

done_in_time=0
i=0
while [ "${i}" -le 60 ]; do
  if ! kill -0 "${pid}" 2>/dev/null; then
    done_in_time=1
    break
  fi
  sleep 1
  i=$((i + 1))
done

fail=0
if [ "${done_in_time}" -ne 1 ]; then
  kill "${pid}" 2>/dev/null
  wait "${pid}" 2>/dev/null
  pid=""
  echo "NG: kantoku fix が 60 秒のうちに終わらない（偽の claude が標準入力を読み切らずに終わったときに止まった）"
  fail=1
else
  wait "${pid}" 2>/dev/null
  pid=""
fi

calls=0
if [ -f "${T}/calls-claude" ]; then
  calls="$(wc -l < "${T}/calls-claude" | tr -d ' ')"
fi
if [ "${calls}" -lt 1 ]; then
  echo "NG: 偽の claude が呼ばれていない（calls-claude が 0 行）"
  fail=1
fi

if [ ! -s "${T}/head-claude" ]; then
  echo "NG: head-claude が無いか空"
  fail=1
else
  size="$(wc -c < "${T}/head-claude" | tr -d ' ')"
  if [ "${size}" != "10" ]; then
    echo "NG: head-claude の大きさが 10 バイトでない（${size} バイト）"
    fail=1
  fi
fi

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
echo "OK: ${calls} 回呼ばれ、頭の 10 バイトを読んで終わり、kantoku fix は 60 秒のうちに終わった"
exit 0
