#!/usr/bin/env bash
# daihon-check: kantoku-prompt-not-arg/s1-c2
# def-hash: sha256:0a5d2fd28d20f09562300bea0899a4279d1a1369929475c7aa62026eaa9f095b
# 自分で決めたコマンド（cmd:）には、頼みが大きくても引数 0 個で、標準入力と
# KANTOKU_PROMPT_FILE に同じ全文が届くことを確かめる。
set -u

ROOT="$(pwd)"

KANTOKU_BIN="${ROOT}/.tools/bin/kantoku"
if [ ! -x "${KANTOKU_BIN}" ]; then
  echo "kantoku の実行ファイルが無い（${KANTOKU_BIN}）" >&2
  exit 77
fi
if [ ! -d "${ROOT}/Daihon/examples/v2" ]; then
  echo "NG: Daihon/examples/v2 が無い"
  exit 1
fi
for tool in git awk cmp; do
  if ! command -v "${tool}" >/dev/null 2>&1; then
    echo "${tool} が無い" >&2
    exit 77
  fi
done

T="$(mktemp -d)"
trap 'rm -rf "${T}"' EXIT

mkdir -p "${T}/bin"
export KANTOKU_STATE_DIR="${T}/s" KANTOKU_DB_PATH="${T}/k.db" KANTOKU_STRONG_MODEL=none
export PATH="${T}/bin:${ROOT}/Daihon/examples/sample-project:${ROOT}/.tools/bin:${PATH}"

# claude の写しを用意して、要件を pad-0001..pad-3000 でふくらませる
W="${T}/w-claude"
cp -R "${ROOT}/Daihon/examples/v2" "${W}"
SC="${W}/daihon/scenarios/session-handoff.md"
if [ ! -f "${SC}" ]; then
  echo "NG: 写しに daihon/scenarios/session-handoff.md が無い"
  exit 1
fi
awk '
  BEGIN { inreq = 0; last = 0 }
  { lines[NR] = $0 }
  /^## / { inreq = ($0 == "## 要件") ? 1 : 0; next }
  inreq && /^- / { last = NR }
  END {
    for (i = 1; i <= NR; i++) {
      print lines[i]
      if (i == last) {
        for (n = 1; n <= 3000; n++) printf "- pad-%04d: ふくらませるための要件 %04d\n", n, n
      }
    }
  }
' "${SC}" > "${T}/sc.md"
mv "${T}/sc.md" "${SC}"
if ! grep -q 'pad-3000' "${SC}"; then
  echo "NG: 要件に pad 行を足せなかった"
  exit 1
fi
(cd "${W}" && git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base) || {
  echo "NG: 写しの git commit に失敗した"
  exit 1
}

# 代役のコマンド
cat > "${T}/agent.sh" <<EOF
echo "\$#" > "${T}/argc.txt"
cat > "${T}/cmd-stdin.txt"
cat "\${KANTOKU_PROMPT_FILE}" > "${T}/cmd-file.txt"
exit 0
EOF

(cd "${W}" && "${KANTOKU_BIN}" fix --scenario session-handoff --yes --no-model --max-retries 1 \
  --worker "cmd:sh ${T}/agent.sh" --json < /dev/null > "${T}/out-cmd.json" 2> "${T}/err-cmd.txt")
code=$?
echo "kantoku fix の終了コード: ${code}"

fail=0
if [ ! -f "${T}/argc.txt" ]; then
  echo "NG: 代役が呼ばれず argc.txt が無い（kantoku fix の終了コード ${code}）"
  tail -n 5 "${T}/err-cmd.txt" >&2
  exit 1
fi
argc="$(tr -d '[:space:]' < "${T}/argc.txt")"
if [ "${argc}" != "0" ]; then
  echo "NG: 代役の受け取った引数の数が 0 でない（${argc}）"
  fail=1
fi
if ! grep -q 'pad-3000' "${T}/cmd-stdin.txt" 2>/dev/null; then
  echo "NG: 代役の標準入力に pad-3000 が無い"
  fail=1
fi
if [ ! -f "${T}/cmd-file.txt" ]; then
  echo "NG: KANTOKU_PROMPT_FILE の中身を写せなかった（cmd-file.txt が無い）"
  fail=1
elif ! cmp -s "${T}/cmd-stdin.txt" "${T}/cmd-file.txt"; then
  echo "NG: 標準入力と KANTOKU_PROMPT_FILE の中身が違う（cmp が 0 でない）"
  fail=1
fi

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
echo "ok: argc=0、標準入力に pad-3000、標準入力と KANTOKU_PROMPT_FILE が一致（$(wc -c < "${T}/cmd-stdin.txt" | tr -d ' ') バイト）"
exit 0
