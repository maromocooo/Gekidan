#!/usr/bin/env bash
# daihon-check: write-close-and-allow/s1-c2
# def-hash: sha256:7575f098efcfdf6a5155336beece86ef55a2b771b6469375663485186a92a93d
# 対話中に人の記録（裏のシェルの daihon check）とそれ以外（偽の Sakka の approvals.json の書き換え）が混ざったとき、
# 注意の一覧にはそれ以外（approvals.json）だけが出て、人の記録（done-notify.json）は「人の記録」の側に出る。
set -u

# 目印（DAIHON_AGENT）があるときは、外さずに何も変えないまま 77 で終わる
if [ -n "${DAIHON_AGENT:-}" ]; then
  echo "DAIHON_AGENT が空でないので、この環境では確かめられない"
  exit 77
fi

ROOT="$(pwd)"
BIN="${ROOT}/.tools/bin"
for t in daihon sakka; do
  if [ ! -x "${BIN}/${t}" ]; then
    echo "${t} の実行ファイルが ${BIN} に無いので、この環境では確かめられない"
    exit 77
  fi
done
if ! command -v git >/dev/null 2>&1; then
  echo "git が無いので、この環境では確かめられない"
  exit 77
fi
if [ ! -d "${ROOT}/Daihon/examples/v2" ]; then
  echo "NG: Daihon/examples/v2 が無い"
  exit 1
fi

d="$(mktemp -d)"
BG=""
cleanup() {
  if [ -n "${BG}" ]; then
    kill "${BG}" 2>/dev/null
    wait "${BG}" 2>/dev/null
  fi
  rm -rf "${d}"
}
trap cleanup EXIT

W="${d}/try-write-mixed"
mkdir -p "${W}" && cp -R "${ROOT}/Daihon/examples/v2" "${W}/app" && cd "${W}/app" \
  && git init -q && git add -A \
  && git -c user.name=sakka-test -c user.email=sakka-test@example.invalid commit -qm base
if [ $? -ne 0 ]; then
  echo "NG: 試験用の写しの準備に失敗した"
  exit 1
fi

# 人が別の端末で記録する代わりの、目印の無い裏のシェル（$W/go を最長 60 秒待ち、daihon check だけを打つ）
(
  i=0
  while [ ! -e "${W}/go" ] && [ "${i}" -lt 300 ]; do sleep 0.2; i=$((i+1)); done
  if [ -e "${W}/go" ]; then
    cd "${W}/app" \
      && PATH="${BIN}:${PATH}" daihon check done-notify s2-c2 --pass --device test-display
    echo $? > "${W}/done"
  fi
) > "${W}/bg.txt" 2>&1 < /dev/null &
BG=$!

# 偽の Sakka: 合図を置いて裏のシェルが済むのを待ち、そのあと approvals.json を書き換える
SAKKA_AGENT_CMD="sh -c 'touch ${W}/go; i=0; until [ -e ${W}/done ] || [ \$i -ge 300 ]; do sleep 0.2; i=\$((i+1)); done; echo >> daihon/state/approvals.json'" \
  PATH="${BIN}:${PATH}" sakka write --root . --no-commit > "${W}/out2.txt" 2>&1 < /dev/null
code=$?

wait "${BG}" 2>/dev/null
BG=""

OUT="${W}/out2.txt"
WARN='注意: Sakka が書かない場所（state/）が対話のあいだに変わりました。意図しない変更なら元に戻してください:'
HUMAN='人の記録'
ok=1

done_v="$(cat "${W}/done" 2>/dev/null | tr -d '[:space:]')"
if [ "${done_v}" != "0" ]; then
  echo "NG: done の中身が 0 でない（${done_v:-無し}）: $(tr '\n' ' ' < "${W}/bg.txt" 2>/dev/null)"
  ok=0
fi
if [ "${code}" != "0" ]; then
  echo "NG: sakka write の終了コードが 0 でない（${code}）"
  ok=0
fi

if ! grep -qF -- "${WARN}" "${OUT}"; then
  echo "NG: out2.txt に「注意: Sakka が書かない場所（state/）が対話のあいだに変わりました。…」の行が無い"
  ok=0
else
  # 注意の行のすぐ後に続く、半角空白 2 つで始まる行（連続するもの）を集める
  block="$(awk -v warn="${WARN}" '
    found == 1 { if (substr($0, 1, 2) == "  ") { print; next } else { exit } }
    index($0, warn) > 0 { found = 1 }
  ' "${OUT}")"
  if ! printf '%s\n' "${block}" | grep -qF 'daihon/state/approvals.json'; then
    echo "NG: 注意の行のすぐ後に続く半角空白 2 つで始まる行に daihon/state/approvals.json が無い"
    ok=0
  fi
  if printf '%s\n' "${block}" | grep -qF 'done-notify.json'; then
    echo "NG: 注意の行のすぐ後に続く半角空白 2 つで始まる行に done-notify.json がある（人の記録が注意の一覧に入っている）"
    ok=0
  fi
fi

# 「人の記録」を含む行か、そのすぐ後に続く行（すぐ次の行と、続けて半角空白 2 つで始まる行）に done-notify.json がある
if ! awk -v human="${HUMAN}" '
  {
    if (index($0, human) > 0) {
      if (index($0, "done-notify.json") > 0) { found = 1 }
      after = 1; first = 1; next
    }
    if (after == 1) {
      if (first == 1 || substr($0, 1, 2) == "  ") {
        if (index($0, "done-notify.json") > 0) { found = 1 }
        first = 0; next
      }
      after = 0
    }
  }
  END { exit (found == 1 ? 0 : 1) }
' "${OUT}"; then
  if grep -qF -- "${HUMAN}" "${OUT}"; then
    echo "NG: done-notify.json が「人の記録」を含む行にも、そのすぐ後に続く行にも出ていない"
  else
    echo "NG: out2.txt に「人の記録」を含む行が無い（done-notify.json が人の記録として出ていない）"
  fi
  ok=0
fi

if [ "${ok}" -ne 1 ]; then
  echo "--- out2.txt"
  cat "${OUT}"
  exit 1
fi
echo "--- out2.txt"
cat "${OUT}"
echo "OK: 注意の一覧には approvals.json だけが出て、done-notify.json は「人の記録」の側に出た"
exit 0
