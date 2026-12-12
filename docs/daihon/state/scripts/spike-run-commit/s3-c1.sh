#!/usr/bin/env bash
# daihon-check: spike-run-commit/s3-c1
# def-hash: sha256:dd12d6799736ac8094f8216f9b597dd99e3174634f6b233e154d7512bea8747e
# 強いモデルが決められなかった（undecided）ときは、設定が有効でも結果を記録せず、台本ディレクトリを含む commit を作らず、index を変えない。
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

git rev-parse HEAD > "${D}/head.txt"

FAKE_RESULT=undecided kantoku spike run global-hotkey --force > "${D}/out.txt" 2>&1
code=$?
echo "exit=${code}"

logout="$(git log --format=%H "$(cat "${D}/head.txt")..HEAD" -- daihon/ 2>&1)"
cached="$(git diff --cached --name-only 2>&1)"
ls daihon/state/spikes/global-hotkey.json
lscode=$?
echo "ls=${lscode}"

[ -z "${logout}" ] || ng "台本ディレクトリを含む commit がある（git log の出力: $(printf '%s' "${logout}" | tr '\n' ' ')）"
[ -z "${cached}" ] || ng "git diff --cached --name-only が空でない: $(printf '%s' "${cached}" | tr '\n' ' ')"
[ "${lscode}" != "0" ] || ng "daihon/state/spikes/global-hotkey.json がある（結果が記録された）"

if [ "${fail}" != "0" ]; then
  echo "--- out.txt ---"
  cat "${D}/out.txt"
  exit 1
fi
exit 0
