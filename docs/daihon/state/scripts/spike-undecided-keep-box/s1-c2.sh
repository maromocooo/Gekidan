#!/usr/bin/env bash
# daihon-check: spike-undecided-keep-box/s1-c2
# def-hash: sha256:39c7d9ab4297f561901c7f1eddd346d550e8eca22de72c5bdecee654eec32396
# 設定なしで、強いモデルが決められなかった（undecided）とき、--json の出力に箱の場所・
# 人が記録するコマンド・commit しなかったことが出て、箱は作業中のフォルダに残り、先行調査は未決のまま。
set -u

ROOT="$(pwd)"
for t in "${ROOT}/.tools/bin/kantoku" "${ROOT}/.tools/bin/daihon" "${ROOT}/Daihon/examples/v2/.daihon.toml"; do
  if [ ! -e "${t}" ]; then
    echo "必要なものが無い: ${t}"
    exit 77
  fi
done
command -v git >/dev/null 2>&1 || { echo "git が無い"; exit 77; }
command -v jq >/dev/null 2>&1 || { echo "jq が無い"; exit 77; }

D="$(mktemp -d)"
trap 'rm -rf "${D}"' EXIT

fail=0
ng() { echo "NG: $*"; fail=1; }

# 準備 S から printf で設定を足す所を除いた準備（設定なし）
(
  cp -R "${ROOT}/Daihon/examples/v2" "${D}/app" && cd "${D}/app" || exit 1
  echo base > memo.txt && git init -q -b dev && git add -A \
    && git -c user.name=t -c user.email=t@example.invalid commit -qm base
) || { echo "NG: 準備（見本の写しと git の初期化）に失敗した"; exit 1; }

cat > "${D}/fake.sh" <<'EOF'
cat > /dev/null
mkdir -p prototypes/global-hotkey/out
echo "# global-hotkey prototype" > prototypes/global-hotkey/README.md
echo "out/" > prototypes/global-hotkey/.gitignore
echo "big" > prototypes/global-hotkey/out/big.bin
r="${FAKE_RESULT:-go}"
echo "KANTOKU_SPIKE_RESULT: ${r}"
if [ "${r}" = "no_go" ]; then
  echo "KANTOKU_SPIKE_CRITERION: p1 unmet"
else
  echo "KANTOKU_SPIKE_CRITERION: p1 met"
fi
echo "KANTOKU_SPIKE_EVIDENCE: 偽の強いモデルで試した"
EOF

(
  cd "${D}/app" || exit 1
  export PATH="${ROOT}/.tools/bin:${PATH}" KANTOKU_STATE_DIR="${D}/ks" KANTOKU_DB_PATH="${D}/k.db" \
    KANTOKU_STRONG_MODEL="cmd:sh ${D}/fake.sh" \
    GIT_AUTHOR_NAME=runner GIT_AUTHOR_EMAIL=runner@example.invalid \
    GIT_COMMITTER_NAME=runner GIT_COMMITTER_EMAIL=runner@example.invalid

  FAKE_RESULT=undecided kantoku spike run global-hotkey --force --json > "${D}/out.json" 2> "${D}/err.txt"
  echo "$?" > "${D}/exit.txt"
  jq -r .outcome "${D}/out.json" > "${D}/outcome.txt" 2>&1
  jq -r .box "${D}/out.json" > "${D}/box.txt" 2>&1
  jq -r '.next | join(" ")' "${D}/out.json" > "${D}/next.txt" 2>&1
  jq -c .commit "${D}/out.json" > "${D}/commit.txt" 2>&1
  git rev-list --count HEAD > "${D}/count.txt" 2>&1
  git status --porcelain > "${D}/status.txt" 2>&1
  ls prototypes/global-hotkey/README.md > /dev/null 2>&1
  echo "$?" > "${D}/ls.txt"
  daihon status > "${D}/dstatus.txt" 2>&1
)

code="$(cat "${D}/exit.txt" 2>/dev/null)"
echo "exit=${code}"
[ "${code}" = "0" ] || ng "exit=${code}（0 でない）"

outcome="$(tr -d '[:space:]' < "${D}/outcome.txt" 2>/dev/null)"
[ "${outcome}" = "undecided" ] || ng "outcome が undecided でない: ${outcome}"

box="$(tr -d '[:space:]' < "${D}/box.txt" 2>/dev/null)"
[ "${box}" = "prototypes/global-hotkey/" ] || ng "box が prototypes/global-hotkey/ でない: ${box}"

for want in 'daihon check spike global-hotkey' '--box'; do
  if ! grep -qF -- "${want}" "${D}/next.txt"; then
    ng "next に「${want}」が無い: $(head -c 300 "${D}/next.txt")"
  fi
done

commit_json="$(cat "${D}/commit.txt" 2>/dev/null)"
made="$(printf '%s' "${commit_json}" | jq -r 'if type == "object" then (.made | tostring) else "none" end' 2>/dev/null)"
[ "${made}" = "false" ] || ng "commit の made が false でない: ${commit_json:-（出力なし）}"
for want in 'git commit' 'prototypes/global-hotkey/'; do
  ok="$(printf '%s' "${commit_json}" | jq -r --arg w "${want}" 'if type == "object" and .command != null and (.command | tostring | contains($w)) then "yes" else "no" end' 2>/dev/null)"
  [ "${ok}" = "yes" ] || ng "commit の command に「${want}」が無い: ${commit_json:-（出力なし）}"
done

count="$(tr -d '[:space:]' < "${D}/count.txt" 2>/dev/null)"
[ "${count}" = "1" ] || ng "commit の数が ${count}（1 のままでない）"

if ! grep -qF 'prototypes/' "${D}/status.txt"; then
  ng "git status --porcelain に prototypes/ を含む行が無い: $(tr '\n' ' ' < "${D}/status.txt" | cut -c1-300)"
fi

lsv="$(tr -d '[:space:]' < "${D}/ls.txt" 2>/dev/null)"
echo "ls=${lsv}"
[ "${lsv}" = "0" ] || ng "ls=${lsv}（prototypes/global-hotkey/README.md が無い）"

if ! grep -F 'global-hotkey' "${D}/dstatus.txt" | grep -qF '未決'; then
  ng "daihon status で global-hotkey が「未決」でない: $(grep -F 'global-hotkey' "${D}/dstatus.txt" | head -3 | tr '\n' ' ')"
fi

if [ "${fail}" != "0" ]; then
  echo "--- out.json ---"
  head -c 1500 "${D}/out.json"
  echo
  echo "--- stderr ---"
  head -c 800 "${D}/err.txt"
  echo
  echo "--- daihon status ---"
  head -c 1500 "${D}/dstatus.txt"
  echo
  exit 1
fi
echo "OK: 決められなかった回も箱が残り、--json に box・next・commit（made=false）が出て、未決のまま"
exit 0
