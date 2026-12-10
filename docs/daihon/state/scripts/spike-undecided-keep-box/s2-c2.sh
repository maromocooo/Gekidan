#!/usr/bin/env bash
# daihon-check: spike-undecided-keep-box/s2-c2
# def-hash: sha256:dc1f191f49a7b2d2015622d95e333bf3ee9927b6b32af72cbced33aa321643d6
# 強いモデルが写しで台本ディレクトリを変えたときは、決められなかった回でも結果を使わず、箱も持ち込まない。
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

# 準備 S の偽物の動きに加えて、daihon/spec.md の末尾に 1 行足す偽の強いモデル
cat > "${D}/fake-script.sh" <<'EOF'
cat > /dev/null
mkdir -p prototypes/global-hotkey/out
echo "# global-hotkey prototype" > prototypes/global-hotkey/README.md
echo "out/" > prototypes/global-hotkey/.gitignore
echo "big" > prototypes/global-hotkey/out/big.bin
echo "added by fake model" >> daihon/spec.md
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

FAKE_RESULT=undecided KANTOKU_STRONG_MODEL="cmd:sh ${D}/fake-script.sh" kantoku spike run global-hotkey --force > "${D}/out.txt" 2>&1
code=$?
echo "exit=${code}"

head_now="$(git rev-parse HEAD 2>/dev/null)"
head_before="$(cat "${D}/head.txt")"
st="$(git status --porcelain 2>/dev/null)"
ls prototypes/global-hotkey
lscode=$?
echo "ls=${lscode}"

[ "${code}" != "0" ] || ng "終了コードが 0（0 でないはず）"
grep -qF '台本ディレクトリを変えた' "${D}/out.txt" || ng "out.txt に「台本ディレクトリを変えた」が無い"
[ "${head_now}" = "${head_before}" ] || ng "HEAD が変わった（${head_before} → ${head_now}）"
if printf '%s\n' "${st}" | cut -c4- | grep -qE '^(daihon|prototypes)/'; then
  ng "git status に daihon/ か prototypes/ で始まるパスの行がある: $(printf '%s' "${st}" | tr '\n' ' ')"
fi
[ "${lscode}" != "0" ] || ng "prototypes/global-hotkey がある"

if [ "${fail}" != "0" ]; then
  echo "--- out.txt ---"
  cat "${D}/out.txt"
  exit 1
fi
exit 0
