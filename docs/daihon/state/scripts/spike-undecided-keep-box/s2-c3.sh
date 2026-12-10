#!/usr/bin/env bash
# daihon-check: spike-undecided-keep-box/s2-c3
# def-hash: sha256:c82701f1e98340bdea96cea71e8b4fb82c5fdb258f68f7eb40e3b1629550ad48
# 強いモデルが写しで試作の箱の外のファイルを変えたときは、決められなかった回でも、
# それを作業中のフォルダに持ち込まず、箱は残し、締めの文にその場所を出す。
set -u

ROOT="$(pwd)"
for t in "${ROOT}/.tools/bin/kantoku" "${ROOT}/Daihon/examples/v2/.daihon.toml"; do
  if [ ! -e "${t}" ]; then
    echo "必要なものが無い: ${t}"
    exit 77
  fi
done
command -v git >/dev/null 2>&1 || { echo "git が無い"; exit 77; }

D="$(mktemp -d)"
trap 'rm -rf "${D}"' EXIT

fail=0
ng() { echo "NG: $*"; fail=1; }

# 準備 S から printf で設定を足す所を除いた準備（設定なし）
cp -R "${ROOT}/Daihon/examples/v2" "${D}/app" && cd "${D}/app" \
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

# 準備 S の偽物の動きに加えて、今いるフォルダの直下に outside.txt を書く偽の強いモデル
cat > "${D}/fake-outside.sh" <<'EOF'
cat > /dev/null
mkdir -p prototypes/global-hotkey/out
echo "# global-hotkey prototype" > prototypes/global-hotkey/README.md
echo "out/" > prototypes/global-hotkey/.gitignore
echo "big" > prototypes/global-hotkey/out/big.bin
echo "outside" > outside.txt
r="${FAKE_RESULT:-go}"
echo "KANTOKU_SPIKE_RESULT: ${r}"
if [ "${r}" = "no_go" ]; then
  echo "KANTOKU_SPIKE_CRITERION: p1 unmet"
else
  echo "KANTOKU_SPIKE_CRITERION: p1 met"
fi
echo "KANTOKU_SPIKE_EVIDENCE: 偽の強いモデルで試した"
EOF

FAKE_RESULT=undecided KANTOKU_STRONG_MODEL="cmd:sh ${D}/fake-outside.sh" kantoku spike run global-hotkey --force > "${D}/out.txt" 2>&1
code=$?
echo "exit=${code}"

ls outside.txt
lo=$?
echo "lo=${lo}"
ls prototypes/global-hotkey/README.md
lb=$?
echo "lb=${lb}"

[ "${code}" = "0" ] || ng "exit=${code}（0 でない）"
[ "${lo}" != "0" ] || ng "作業中のフォルダに outside.txt がある（持ち込まれた）"
[ "${lb}" = "0" ] || ng "lb=${lb}（prototypes/global-hotkey/README.md が無い）"
grep -qF '試作の箱の外のファイルが変わりました（戻していません）' "${D}/out.txt" \
  || ng "out.txt に「試作の箱の外のファイルが変わりました（戻していません）」が無い"
grep -qF 'outside.txt' "${D}/out.txt" || ng "out.txt に outside.txt が無い"

if [ "${fail}" != "0" ]; then
  echo "--- out.txt ---"
  cat "${D}/out.txt"
  exit 1
fi
exit 0
