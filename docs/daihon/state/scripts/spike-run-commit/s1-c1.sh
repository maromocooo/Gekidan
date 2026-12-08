#!/usr/bin/env bash
# daihon-check: spike-run-commit/s1-c1
# def-hash: sha256:0f1434e6d13381812fc74635ccc0d6b82ad0643a26d993beb7d32a239a9c51cd
# 設定（[commit] spikes = true）が有効なら、spike run が自分の書いたものだけを commit する。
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

echo x > notes.txt && git add notes.txt && echo edit >> memo.txt

FAKE_RESULT=no_go kantoku spike run global-hotkey --force > "${D}/out.txt" 2>&1
code=$?
echo "exit=${code}"

count="$(git rev-list --count HEAD 2>/dev/null)"
last="$(git log -1 --format='%an|%s' 2>/dev/null)"
files="$(git show --name-only --format= HEAD 2>/dev/null | sed '/^$/d')"
st="$(git status --porcelain 2>/dev/null)"
short="$(git rev-parse --short=7 HEAD 2>/dev/null)"

[ "${code}" = "0" ] || ng "exit=${code}（0 でない）"
[ "${count}" = "2" ] || ng "commit の数が ${count}（2 でない）"

author="${last%%|*}"
subject="${last#*|}"
[ "${author}" = "runner" ] || ng "HEAD の名義が ${author}（runner でない）"
case "${subject}" in *"kantoku spike run global-hotkey"*) ;; *) ng "HEAD の題名に kantoku spike run global-hotkey が無い: ${subject}" ;; esac
case "${subject}" in *no_go*) ;; *) ng "HEAD の題名に no_go が無い: ${subject}" ;; esac

nfiles="$(printf '%s\n' "${files}" | sed '/^$/d' | wc -l | tr -d ' ')"
for f in daihon/state/spikes/global-hotkey.json prototypes/global-hotkey/.gitignore prototypes/global-hotkey/README.md; do
  printf '%s\n' "${files}" | grep -qxF "${f}" || ng "HEAD の commit に ${f} が無い"
done
nfind="$(printf '%s\n' "${files}" | grep -cE '^daihon/state/findings/f-.*-global-hotkey-1\.json$')"
[ "${nfind}" = "1" ] || ng "HEAD の commit の発見ファイルが ${nfind} 個（1 でない）"
[ "${nfiles}" = "4" ] || ng "HEAD の commit のファイルが ${nfiles} 個（4 でない）: $(printf '%s' "${files}" | tr '\n' ' ')"
if printf '%s\n' "${files}" | grep -q '/out/'; then
  ng "HEAD の commit に out/ の下のファイルがある"
fi

printf '%s\n' "${st}" | grep -qF 'A  notes.txt' || ng "git status に 'A  notes.txt' の行が無い"
printf '%s\n' "${st}" | grep -qF ' M memo.txt' || ng "git status に ' M memo.txt' の行が無い"
if printf '%s\n' "${st}" | cut -c4- | grep -qE '^(daihon|prototypes)/'; then
  ng "git status に daihon/ か prototypes/ で始まるパスの行がある: $(printf '%s' "${st}" | tr '\n' ' ')"
fi

if [ -z "${short}" ] || ! grep -qF "${short}" "${D}/out.txt"; then
  ng "out.txt に HEAD の commit の先頭 7 文字（${short}）が無い"
fi

if [ "${fail}" != "0" ]; then
  echo "--- out.txt ---"
  cat "${D}/out.txt"
  exit 1
fi
echo "OK: ${last} / ${short}"
exit 0
