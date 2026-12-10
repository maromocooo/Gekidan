#!/usr/bin/env bash
# daihon-check: spike-undecided-keep-box/s1-c1
# def-hash: sha256:cd10f9426111a14113c7a91f6c475eb1b3a2fc4aef07fc84f64346055e263c71
# 決められなかった回（undecided）も、試作の箱が残り、設定が有効なら箱だけが commit される。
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

# 準備 S（spike-run-commit の s1-c1 と同じ）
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

echo x > notes.txt && git add notes.txt && echo edit >> memo.txt \
  || { echo "NG: index に積んだファイルと変更を作れなかった"; exit 1; }
ls daihon/state/findings | wc -l > "${D}/nf.txt"

FAKE_RESULT=undecided kantoku spike run global-hotkey --force > "${D}/out.txt" 2>&1
code=$?
echo "exit=${code}"

count="$(git rev-list --count HEAD 2>/dev/null)"
subject="$(git log -1 --format=%s 2>/dev/null)"
files="$(git show --name-only --format= HEAD 2>/dev/null | sed '/^$/d')"
st="$(git status --porcelain 2>/dev/null)"
short="$(git rev-parse --short=7 HEAD 2>/dev/null)"
ls daihon/state/spikes/global-hotkey.json >/dev/null 2>&1
lsc=$?
echo "ls=${lsc}"
nf_before="$(tr -d ' ' < "${D}/nf.txt")"
nf_after="$(ls daihon/state/findings | wc -l | tr -d ' ')"

[ "${code}" = "0" ] || ng "exit=${code}（0 でない）"
[ "${count}" = "2" ] || ng "commit の数が ${count}（2 でない）"

case "${subject}" in *"kantoku spike run global-hotkey"*) ;; *) ng "HEAD の題名に kantoku spike run global-hotkey が無い: ${subject}" ;; esac
case "${subject}" in *undecided*) ;; *) ng "HEAD の題名に undecided が無い: ${subject}" ;; esac

nfiles="$(printf '%s\n' "${files}" | sed '/^$/d' | wc -l | tr -d ' ')"
for f in prototypes/global-hotkey/.gitignore prototypes/global-hotkey/README.md; do
  printf '%s\n' "${files}" | grep -qxF "${f}" || ng "HEAD の commit に ${f} が無い"
done
[ "${nfiles}" = "2" ] || ng "HEAD の commit のファイルが ${nfiles} 個（2 でない）: $(printf '%s' "${files}" | tr '\n' ' ')"
if printf '%s\n' "${files}" | grep -q '^daihon/'; then
  ng "HEAD の commit に daihon/ で始まるファイルがある"
fi
if printf '%s\n' "${files}" | grep -q '/out/'; then
  ng "HEAD の commit に out/ の下のファイルがある"
fi

printf '%s\n' "${st}" | grep -qF 'A  notes.txt' || ng "git status に 'A  notes.txt' の行が無い"
printf '%s\n' "${st}" | grep -qF ' M memo.txt' || ng "git status に ' M memo.txt' の行が無い"
if printf '%s\n' "${st}" | cut -c4- | grep -qE '^(daihon|prototypes)/'; then
  ng "git status に daihon/ か prototypes/ で始まるパスの行がある: $(printf '%s' "${st}" | tr '\n' ' ')"
fi

[ "${lsc}" != "0" ] || ng "daihon/state/spikes/global-hotkey.json がある（結果が記録された）"
[ "${nf_after}" = "${nf_before}" ] || ng "発見の数が ${nf_after}（前は ${nf_before}）"

for w in '記録していません' 'prototypes/global-hotkey/' 'daihon check spike global-hotkey' '--box'; do
  grep -qF -- "${w}" "${D}/out.txt" || ng "out.txt に「${w}」が無い"
done
if [ -z "${short}" ] || ! grep -qF -- "${short}" "${D}/out.txt"; then
  ng "out.txt に HEAD の commit の先頭 7 文字（${short}）が無い"
fi

if [ "${fail}" != "0" ]; then
  echo "--- out.txt ---"
  cat "${D}/out.txt"
  exit 1
fi
echo "OK: ${subject} / ${short}"
exit 0
