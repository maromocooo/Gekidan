#!/usr/bin/env bash
# daihon-check: write-close-and-allow/s1-c2
# def-hash: sha256:d26841e51dee97e25ad9344303459abc2fb35090524c13384d396ce1ed5047d0
# 人の記録とそれ以外が混ざったとき、注意の一覧にはそれ以外（approvals.json）だけが出て、
# 人の記録（done-notify.json）は「人の記録」の行の側に出る
set -u

ROOT="$(pwd)"
for t in daihon sakka; do
  if [ ! -x "${ROOT}/.tools/bin/${t}" ]; then
    echo "${t} の実行ファイルが無いので実行できない"
    exit 77
  fi
done
if [ ! -d "${ROOT}/Daihon/examples/v2" ]; then
  echo "Daihon/examples/v2 が無いので実行できない"
  exit 77
fi
command -v git >/dev/null 2>&1 || { echo "git が無いので実行できない"; exit 77; }

mkdir -p "${ROOT}/.tmp"
W="$(mktemp -d "${ROOT}/.tmp/try-write-mixed.XXXXXX")"
trap 'rm -rf "${W}"' EXIT

cp -R "${ROOT}/Daihon/examples/v2" "${W}/app" || { echo "NG: 見本の写しが作れない"; exit 1; }
cd "${W}/app" || { echo "NG: 写しに入れない"; exit 1; }
git init -q && git add -A && git -c user.name=sakka-test -c user.email=sakka-test@example.invalid commit -qm base \
  || { echo "NG: 写しの git の準備に失敗した"; exit 1; }

PATH="${ROOT}/.tools/bin:${PATH}" \
SAKKA_AGENT_CMD="sh -c 'daihon check done-notify s2-c2 --pass --device test-display && echo >> daihon/state/approvals.json'" \
  sakka write --root . --no-commit > "${W}/out2.txt" 2>&1
code=$?

OUT="${W}/out2.txt"
WARN='注意: Sakka が書かない場所（state/）が対話のあいだに変わりました。意図しない変更なら元に戻してください:'
fail=0

if [ "${code}" != "0" ]; then
  echo "NG: sakka write の終了コードが 0 でない（${code}）"
  fail=1
fi

if ! grep -qF -- "${WARN}" "${OUT}"; then
  echo "NG: out2.txt に「注意: Sakka が書かない場所（state/）が対話のあいだに変わりました。…」の行が無い"
  fail=1
else
  # 注意の行のすぐ後に続く、半角空白 2 つで始まる行（連続するもの）を集める
  block="$(awk -v warn="${WARN}" '
    found == 1 { if (substr($0, 1, 2) == "  ") { print; next } else { exit } }
    index($0, warn) > 0 { found = 1 }
  ' "${OUT}")"
  if ! printf '%s\n' "${block}" | grep -qF 'daihon/state/approvals.json'; then
    echo "NG: 注意の行のすぐ後に続く半角空白 2 つで始まる行に daihon/state/approvals.json が無い"
    fail=1
  fi
  if printf '%s\n' "${block}" | grep -qF 'done-notify.json'; then
    echo "NG: 注意の行のすぐ後に続く半角空白 2 つで始まる行に done-notify.json がある（人の記録が注意の一覧に入っている）"
    fail=1
  fi
fi

# 「人の記録」を含む行か、そのすぐ後に続く行（すぐ次の行と、続けて半角空白 2 つで始まる行）に done-notify.json がある
HUMAN='人の記録'
if ! awk -v human="${HUMAN}" '
  {
    if (index($0, human) > 0) {
      if (index($0, "done-notify.json") > 0) { ok = 1 }
      after = 1; first = 1; next
    }
    if (after == 1) {
      if (first == 1 || substr($0, 1, 2) == "  ") {
        if (index($0, "done-notify.json") > 0) { ok = 1 }
        first = 0; next
      }
      after = 0
    }
  }
  END { exit (ok == 1 ? 0 : 1) }
' "${OUT}"; then
  if grep -qF -- "${HUMAN}" "${OUT}"; then
    echo "NG: done-notify.json が「人の記録」を含む行にも、そのすぐ後に続く行にも出ていない"
  else
    echo "NG: out2.txt に「人の記録」を含む行が無い（done-notify.json が人の記録として出ていない）"
  fi
  fail=1
fi

if [ "${fail}" -ne 0 ]; then
  echo "--- out2.txt ---"
  cat "${OUT}"
  exit 1
fi
exit 0
