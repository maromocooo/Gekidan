#!/usr/bin/env bash
# daihon-check: spike-run-commit/s2-c2
# def-hash: sha256:0e9bdb3115d67cf5be1240617293f3f76484d6d3b03b4c9830f12b37dcd11434
# HEAD がブランチを指していない（a）と、git の名義が無い（b）では、設定が有効でも commit できない。
# 結果だけ記録して終了コード 0 で終わり、HEAD と index を変えず、締めの行にコマンドを出す。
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

BASE="$(mktemp -d)"
trap 'rm -rf "${BASE}"' EXIT

fail=0
ng() { echo "NG: $*"; fail=1; }

# 1 つの準備で確かめる。$1 = ラベル（a = detach / b = 名義なし）
run_case() {
  label="$1"
  D="${BASE}/${label}"
  mkdir -p "${D}"
  (
    cp -R "${ROOT}/Daihon/examples/v2" "${D}/app" && cd "${D}/app" || exit 1
    printf '\n[commit]\nspikes = true\n' >> .daihon.toml || exit 1
    echo base > memo.txt && git init -q -b dev && git add -A \
      && git -c user.name=t -c user.email=t@example.invalid commit -qm base
  ) || { ng "(${label}) 準備（見本の写しと git の初期化）に失敗した"; return; }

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
      KANTOKU_STRONG_MODEL="cmd:sh ${D}/fake.sh"
    if [ "${label}" = "a" ]; then
      export GIT_AUTHOR_NAME=runner GIT_AUTHOR_EMAIL=runner@example.invalid \
        GIT_COMMITTER_NAME=runner GIT_COMMITTER_EMAIL=runner@example.invalid
      git checkout -q --detach || exit 1
    else
      unset GIT_AUTHOR_NAME GIT_AUTHOR_EMAIL GIT_COMMITTER_NAME GIT_COMMITTER_EMAIL EMAIL
      git config user.useConfigOnly true || exit 1
      : > "${D}/empty-gitconfig"
      export GIT_CONFIG_GLOBAL="${D}/empty-gitconfig" GIT_CONFIG_NOSYSTEM=1
    fi

    git rev-parse HEAD > "${D}/head.txt"
    kantoku spike run global-hotkey --force > "${D}/out.txt" 2>&1
    echo "$?" > "${D}/exit.txt"
    git rev-parse HEAD > "${D}/head-after.txt" 2>&1
    git diff --cached --name-only > "${D}/cached.txt" 2>&1
    jq -r .result daihon/state/spikes/global-hotkey.json > "${D}/result.txt" 2>&1
  ) || { ng "(${label}) 準備（detach か名義を消す所）に失敗した"; return; }

  code="$(cat "${D}/exit.txt" 2>/dev/null)"
  echo "(${label}) exit=${code}"
  [ "${code}" = "0" ] || ng "(${label}) exit=${code}（0 でない）"

  before="$(tr -d '[:space:]' < "${D}/head.txt" 2>/dev/null)"
  after="$(tr -d '[:space:]' < "${D}/head-after.txt" 2>/dev/null)"
  if [ -z "${before}" ] || [ "${before}" != "${after}" ]; then
    ng "(${label}) HEAD が変わった: ${before} → ${after}"
  fi

  if [ -n "$(tr -d '[:space:]' < "${D}/cached.txt" 2>/dev/null)" ]; then
    ng "(${label}) git diff --cached --name-only が空でない: $(tr '\n' ' ' < "${D}/cached.txt" | cut -c1-300)"
  fi

  result="$(tr -d '[:space:]' < "${D}/result.txt" 2>/dev/null)"
  [ "${result}" = "go" ] || ng "(${label}) jq -r .result が go でない: ${result}"

  wants="git commit|daihon/state/spikes/global-hotkey.json"
  if [ "${label}" = "b" ]; then
    wants="${wants}|git config"
  fi
  old_ifs="${IFS}"
  IFS='|'
  for want in ${wants}; do
    if ! grep -qF -- "${want}" "${D}/out.txt"; then
      ng "(${label}) out.txt に「${want}」が無い"
    fi
  done
  IFS="${old_ifs}"

  if [ "${fail}" != "0" ]; then
    echo "--- (${label}) out.txt ---"
    head -c 1500 "${D}/out.txt"
    echo
  fi
}

run_case a
run_case b

if [ "${fail}" != "0" ]; then
  exit 1
fi
echo "OK: (a)(b) とも commit せず結果だけ記録し、HEAD と index を変えずにコマンドを出した"
exit 0
