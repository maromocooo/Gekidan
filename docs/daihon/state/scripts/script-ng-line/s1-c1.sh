#!/usr/bin/env bash
# daihon-check: script-ng-line/s1-c1
# def-hash: sha256:cb7ab3c6e7c7de0eef9abd71dad126318df7e3b55251d5d110e8328819f0272d
# 偽の強いモデルで初回の検証の依頼文を受け取り、スクリプトの決まりに NG: の項目があるか確かめる
set -u

ROOT="$(pwd)"
if [ -x "${ROOT}/Kantoku/target/release/kantoku" ]; then
  KANTOKU_BIN="${ROOT}/Kantoku/target/release/kantoku"
elif command -v kantoku >/dev/null 2>&1; then
  KANTOKU_BIN="$(command -v kantoku)"
else
  echo "kantoku が見つからない" >&2
  exit 77
fi
if [ ! -d "${ROOT}/Daihon/examples/v2" ] || [ ! -x "${ROOT}/Daihon/examples/sample-project/sample-cli" ]; then
  echo "Daihon/examples が無い" >&2
  exit 77
fi
command -v git >/dev/null 2>&1 || { echo "git が無い" >&2; exit 77; }

D="$(mktemp -d)"
trap 'rm -rf "${D}"' EXIT
W="${D}/w"

cp -R "${ROOT}/Daihon/examples/v2" "${W}" || { echo "NG: 見本を写せない"; exit 1; }
cd "${W}" || exit 1
printf '%s\n' '- [auto] s2-c2: 空の SAMPLE_CLI_HOME で sample-cli init alpha と sample-cli init beta を実行し、sample-cli list を実行する → alpha と beta が 1 行ずつ出る' >> daihon/scenarios/session-start.md
git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base || { echo "NG: 写しの git の準備に失敗"; exit 1; }

# 渡された依頼文をそのまま prompt.txt に写し、スクリプトを書かずに終わる偽の強いモデル
cat > "${D}/fake.sh" <<FAKE
cat > "${D}/prompt.txt"
FAKE

PATH="${ROOT}/Daihon/examples/sample-project:${PATH}" KANTOKU_STRONG_MODEL="cmd:sh ${D}/fake.sh" \
  "${KANTOKU_BIN}" watch --root . --once --scenario session-start --force >"${D}/watch.log" 2>&1 || true

P="${D}/prompt.txt"
if [ ! -s "${P}" ]; then
  echo "NG: 偽の強いモデルに依頼文が渡らなかった（prompt.txt が無い）"
  cat "${D}/watch.log"
  exit 1
fi

fail=0
n="$(grep -n '^スクリプトの決まり' "${P}" | head -n 1 | cut -d: -f1)"
if [ -z "${n}" ]; then
  echo "NG: 「スクリプトの決まり」で始まる行が無い"
  fail=1
else
  tail -n "+$((n + 1))" "${P}" > "${D}/after.txt"
  if ! grep -e '^- ' "${D}/after.txt" | grep -F 'NG:' | grep -qF '落ち'; then
    echo "NG: 「スクリプトの決まり」より後ろに、- で始まり NG: と 落ち を含む行が無い"
    fail=1
  fi
  if ! grep -q -e '^- 書く場所（リポジトリのルートから）: ' "${D}/after.txt"; then
    echo "NG: 「スクリプトの決まり」より後ろに「- 書く場所（リポジトリのルートから）: 」で始まる行が無い"
    fail=1
  fi
fi
if ! grep -qF '# daihon-check:' "${P}"; then
  echo "NG: prompt.txt に # daihon-check: が無い"
  fail=1
fi
if ! grep -qF '# def-hash:' "${P}"; then
  echo "NG: prompt.txt に # def-hash: が無い"
  fail=1
fi

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
echo "OK: 依頼文のスクリプトの決まりに NG: の項目・書く場所の行・daihon-check と def-hash がある"
exit 0
