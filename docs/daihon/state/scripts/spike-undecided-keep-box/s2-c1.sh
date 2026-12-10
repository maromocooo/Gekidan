#!/usr/bin/env bash
# daihon-check: spike-undecided-keep-box/s2-c1
# def-hash: sha256:8909db51104b49be88605817edd371478025d29715b86a03ad6ff24ea7a2def4
# 強いモデルが決められず、試作の箱も作らなかったときは、今までどおり終了コード 1 で「試作の箱はありません」が出て、HEAD・index を変えず、箱も無く、--json の box は null。
set -u

ROOT="$(pwd)"
for t in "${ROOT}/.tools/bin/kantoku" "${ROOT}/Daihon/examples/v2/.daihon.toml"; do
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

# 準備 S
cp -R "${ROOT}/Daihon/examples/v2" "${D}/app" && cd "${D}/app" \
  && printf '\n[commit]\nspikes = true\n' >> .daihon.toml \
  && echo base > memo.txt && git init -q -b dev && git add -A \
  && git -c user.name=t -c user.email=t@example.invalid commit -qm base \
  || { echo "NG: 準備（見本の写しと git の初期化）に失敗した"; exit 1; }

export PATH="${ROOT}/.tools/bin:${PATH}" KANTOKU_STATE_DIR="${D}/ks" KANTOKU_DB_PATH="${D}/k.db" \
  KANTOKU_STRONG_MODEL="cmd:sh ${D}/fake.sh" \
  GIT_AUTHOR_NAME=runner GIT_AUTHOR_EMAIL=runner@example.invalid \
  GIT_COMMITTER_NAME=runner GIT_COMMITTER_EMAIL=runner@example.invalid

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

# 箱を作らない偽の強いモデル
cat > "${D}/fake-nobox.sh" <<'EOF'
cat > /dev/null
echo "KANTOKU_SPIKE_RESULT: undecided"
echo "KANTOKU_SPIKE_EVIDENCE: 見られないので決められない"
EOF

git rev-parse HEAD > "${D}/head.txt"

KANTOKU_STRONG_MODEL="cmd:sh ${D}/fake-nobox.sh" kantoku spike run global-hotkey --force > "${D}/out.txt" 2>&1
code=$?
echo "exit=${code}"
KANTOKU_STRONG_MODEL="cmd:sh ${D}/fake-nobox.sh" kantoku spike run global-hotkey --force --json > "${D}/out.json"
echo "exit_json=$?"

head_now="$(git rev-parse HEAD 2>/dev/null)"
head_before="$(cat "${D}/head.txt")"
cached="$(git diff --cached --name-only 2>/dev/null)"
ls prototypes/global-hotkey
lscode=$?
echo "ls=${lscode}"
box="$(jq -r .box "${D}/out.json" 2>/dev/null)"
echo "box=${box}"

[ "${code}" = "1" ] || ng "1 回目の終了コードが 1 でない（exit=${code}）"
grep -qF '記録していません' "${D}/out.txt" || ng "out.txt に「記録していません」が無い"
grep -qF '試作の箱はありません' "${D}/out.txt" || ng "out.txt に「試作の箱はありません」が無い"
[ "${head_now}" = "${head_before}" ] || ng "HEAD が変わった（${head_before} → ${head_now}）"
[ -z "${cached}" ] || ng "git diff --cached --name-only が空でない: $(printf '%s' "${cached}" | tr '\n' ' ')"
[ "${lscode}" != "0" ] || ng "prototypes/global-hotkey がある"
[ "${box}" = "null" ] || ng "jq -r .box の出力が null でない（${box}）"

if [ "${fail}" != "0" ]; then
  echo "--- out.txt ---"
  cat "${D}/out.txt"
  echo "--- out.json ---"
  cat "${D}/out.json"
  exit 1
fi
exit 0
