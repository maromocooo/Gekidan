#!/usr/bin/env bash
# daihon-check: spike-run-commit/s1-c2
# def-hash: sha256:b8d4b1b035d148d4014a3f87bd4213ea070b3e57ac55e95e97d31452346d202f
# 設定（[commit] spikes = true）が有効で結果が go のとき、spike run --json が結果と試作の箱だけを commit し、
# JSON の commit に made=true と HEAD の id が出る。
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

kantoku spike run global-hotkey --force --json > "${D}/out.json"
code=$?
echo "exit=${code}"

files="$(git show --name-only --format= HEAD 2>/dev/null | sed '/^$/d')"
head_id="$(git rev-parse HEAD 2>/dev/null)"
st="$(git status --porcelain 2>/dev/null)"
commit_json="$(jq -c .commit "${D}/out.json" 2>/dev/null)"
status_out="$(daihon status 2>&1)"

[ "${code}" = "0" ] || ng "exit=${code}（0 でない）"

# HEAD の commit のファイルはこの 3 つだけ
expected="$(printf '%s\n' daihon/state/spikes/global-hotkey.json prototypes/global-hotkey/.gitignore prototypes/global-hotkey/README.md | sort)"
actual="$(printf '%s\n' "${files}" | sed '/^$/d' | sort)"
if [ "${actual}" != "${expected}" ]; then
  ng "HEAD の commit のファイルが期待の 3 つと違う: $(printf '%s' "${actual}" | tr '\n' ' ' | cut -c1-300)"
fi

# git status に .kantoku/ と .daihon/ で始まるパスのほかの行が無い
others="$(printf '%s\n' "${st}" | sed '/^$/d' | cut -c4- | grep -vE '^"?\.(kantoku|daihon)/')"
if [ -n "${others}" ]; then
  ng "git status に .kantoku/ と .daihon/ のほかの行がある: $(printf '%s' "${others}" | tr '\n' ' ')"
fi

# jq の .commit
made="$(printf '%s' "${commit_json}" | jq -r 'if type == "object" then (.made | tostring) else "なし" end' 2>/dev/null)"
cid="$(printf '%s' "${commit_json}" | jq -r 'if type == "object" and (.id | type) == "string" then .id else "" end' 2>/dev/null)"
[ "${made}" = "true" ] || ng "jq -c .commit の made が true でない: ${commit_json:-（出力なし）}"
if [ -z "${cid}" ]; then
  ng "jq -c .commit に id が無い: ${commit_json:-（出力なし）}"
else
  case "${head_id}" in
    "${cid}"*) ;;
    *) ng "commit の id（${cid}）が HEAD（${head_id}）の先頭と一致しない" ;;
  esac
fi

# daihon status で global-hotkey が「可」
if ! printf '%s\n' "${status_out}" | grep -qE '^[[:space:]]*global-hotkey[[:space:]]+可([[:space:]]|$)'; then
  ng "daihon status で global-hotkey が「可」になっていない: $(printf '%s\n' "${status_out}" | grep -F global-hotkey | tr '\n' ' ')"
fi

if [ "${fail}" != "0" ]; then
  echo "--- out.json ---"
  head -c 2000 "${D}/out.json"
  echo
  exit 1
fi
echo "OK: ${head_id} / ${commit_json}"
exit 0
