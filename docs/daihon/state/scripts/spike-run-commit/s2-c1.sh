#!/usr/bin/env bash
# daihon-check: spike-run-commit/s2-c1
# def-hash: sha256:c5453019e1d62f09eaf8c202d91e4936cf811b34e3c48217d3d8828ac44ba85f
# 設定なし（a）と、真偽値でない設定 spikes = "yes"（b）では、spike run は結果だけ記録して commit せず、
# 締めの行に commit しなかったことと、自分で打つコマンドと、有効にする書き方を出す。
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

BASE="$(mktemp -d)"
trap 'rm -rf "${BASE}"' EXIT

fail=0
ng() { echo "NG: $*"; fail=1; }

# 1 つの準備で確かめる。$1 = ラベル（a / b）、$2 = 設定の足し方（none / yes）
run_case() {
  label="$1"
  mode="$2"
  D="${BASE}/${label}"
  mkdir -p "${D}"
  (
    cp -R "${ROOT}/Daihon/examples/v2" "${D}/app" && cd "${D}/app" || exit 1
    if [ "${mode}" = "yes" ]; then
      printf '\n[commit]\nspikes = "yes"\n' >> .daihon.toml || exit 1
    fi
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
      KANTOKU_STRONG_MODEL="cmd:sh ${D}/fake.sh" \
      GIT_AUTHOR_NAME=runner GIT_AUTHOR_EMAIL=runner@example.invalid \
      GIT_COMMITTER_NAME=runner GIT_COMMITTER_EMAIL=runner@example.invalid

    kantoku spike run global-hotkey --force > "${D}/out.txt" 2>&1
    echo "$?" > "${D}/exit.txt"
    git rev-list --count HEAD > "${D}/count.txt" 2>&1
    git status --porcelain > "${D}/status.txt" 2>&1
    jq -r .result daihon/state/spikes/global-hotkey.json > "${D}/result.txt" 2>&1
    daihon status > /dev/null 2>&1
    echo "$?" > "${D}/st.txt"
    if [ "${mode}" = "none" ]; then
      kantoku spike run global-hotkey --force --json > "${D}/out.json" 2> "${D}/json-err.txt"
      jq -c .commit "${D}/out.json" > "${D}/commit.txt" 2>&1
    fi
  )

  code="$(cat "${D}/exit.txt" 2>/dev/null)"
  echo "(${label}) exit=${code}"
  [ "${code}" = "0" ] || ng "(${label}) exit=${code}（0 でない）"

  count="$(tr -d '[:space:]' < "${D}/count.txt" 2>/dev/null)"
  [ "${count}" = "1" ] || ng "(${label}) commit の数が ${count}（1 のままでない）"

  if ! grep -qF 'daihon/state/spikes/global-hotkey.json' "${D}/status.txt"; then
    ng "(${label}) git status --porcelain に daihon/state/spikes/global-hotkey.json を含む行が無い: $(tr '\n' ' ' < "${D}/status.txt" | cut -c1-300)"
  fi
  if ! grep -qF 'prototypes/' "${D}/status.txt"; then
    ng "(${label}) git status --porcelain に prototypes/ を含む行が無い: $(tr '\n' ' ' < "${D}/status.txt" | cut -c1-300)"
  fi

  result="$(tr -d '[:space:]' < "${D}/result.txt" 2>/dev/null)"
  [ "${result}" = "go" ] || ng "(${label}) jq -r .result が go でない: ${result}"

  st="$(tr -d '[:space:]' < "${D}/st.txt" 2>/dev/null)"
  [ "${st}" = "0" ] || ng "(${label}) daihon status の終了コードが ${st}（0 でない）"

  for want in 'git commit' 'daihon/state/spikes/global-hotkey.json' 'prototypes/global-hotkey/' 'spikes = true'; do
    if ! grep -qF -- "${want}" "${D}/out.txt"; then
      ng "(${label}) out.txt に「${want}」が無い"
    fi
  done

  if [ "${mode}" = "none" ]; then
    commit_json="$(cat "${D}/commit.txt" 2>/dev/null)"
    made="$(printf '%s' "${commit_json}" | jq -r 'if type == "object" then (.made | tostring) else "none" end' 2>/dev/null)"
    reason_ok="$(printf '%s' "${commit_json}" | jq -r 'if type == "object" and (.reason | type) == "string" and (.reason | length) > 0 then "yes" else "no" end' 2>/dev/null)"
    cmd_ok="$(printf '%s' "${commit_json}" | jq -r 'if type == "object" and .command != null and (.command | tostring | contains("git commit")) then "yes" else "no" end' 2>/dev/null)"
    [ "${made}" = "false" ] || ng "(${label}) jq -c .commit の made が false でない: ${commit_json:-（出力なし）}"
    [ "${reason_ok}" = "yes" ] || ng "(${label}) jq -c .commit の reason が空でない文字列でない: ${commit_json:-（出力なし）}"
    [ "${cmd_ok}" = "yes" ] || ng "(${label}) jq -c .commit の command に git commit が無い: ${commit_json:-（出力なし）}"
  fi

  if [ "${fail}" != "0" ]; then
    echo "--- (${label}) out.txt ---"
    head -c 1500 "${D}/out.txt"
    echo
  fi
}

run_case a none
run_case b yes

if [ "${fail}" != "0" ]; then
  exit 1
fi
echo "OK: (a)(b) とも commit せず結果だけ記録し、コマンドを出した"
exit 0
