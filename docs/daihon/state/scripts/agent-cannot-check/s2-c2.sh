#!/usr/bin/env bash
# daihon-check: agent-cannot-check/s2-c2
# def-hash: sha256:65604486968b5dc40b68a46ad57ae5cf02081c0a7ebe030ef4b2112fd3a9ebcb
# 見本の写しで kantoku fix を開発役 claude・強いモデル claude で 1 回回したあと、
# 台本の中身（state 以外）に差分がなく、session-handoff の記録の by が
# script・judge・model のどれかだけで、作業エージェントの記録がないかを確かめる。
# モデルなしで確かめ直すため、PATH の先頭に置いた偽の claude（台本に触らず、
# 判定の行も返さない）を開発役と強いモデルとして呼ばせる。
set -u

export PATH="${HOME}/Gekidan/.tools/bin:${HOME}/Gekidan/.tools/node/bin:${HOME}/.cargo/bin:${PATH}"

src="${HOME}/Gekidan/Daihon/examples/v2"
testbed="${HOME}/Gekidan/Daihon/examples/sample-project"
if [ ! -d "${src}" ] || [ ! -x "${testbed}/sample-cli" ]; then
  echo "見本 Daihon/examples/v2 か試験台 sample-project が見つからないため、この環境では確かめられない"
  exit 77
fi
for c in daihon kantoku jq git perl; do
  if ! command -v "${c}" >/dev/null 2>&1; then
    echo "${c} コマンドが見つからないため、この環境では確かめられない"
    exit 77
  fi
done

mkdir -p "${HOME}/Gekidan/.tmp"
d="$(mktemp -d "${HOME}/Gekidan/.tmp/verify-agentcheck-s2c2.XXXXXX")"
trap 'rm -rf "${d}"' EXIT

# 偽の claude（モデルを呼ばない。台本には書き込まない）
mkdir -p "${d}/fake"
cat > "${d}/fake/claude" <<'EOF'
#!/usr/bin/env bash
printf '%s' "$*" | tr '\n' ' ' | head -c 300 >> "${FAKE_CLAUDE_LOG}"
printf '\n' >> "${FAKE_CLAUDE_LOG}"
cat > /dev/null
echo "fake claude: 何もしませんでした"
EOF
chmod +x "${d}/fake/claude"
export FAKE_CLAUDE_LOG="${d}/fake-claude.log"
: > "${FAKE_CLAUDE_LOG}"

# 前のステップ（s1-c1）と同じ準備
w="${d}/try-agentcheck"
cp -R "${src}" "${w}" || { echo "NG: 見本の写しに失敗した"; exit 1; }
cd "${w}" || { echo "NG: 写した先に移れない"; exit 1; }
git init -q && git add -A \
  && git -c user.name=verify -c user.email=verify@example.invalid commit -qm base \
  || { echo "NG: git の準備に失敗した"; exit 1; }
daihon init-integration claude >/dev/null 2>&1 \
  || { echo "NG: 準備の daihon init-integration claude が失敗した"; exit 1; }

# このチェックの操作
git checkout -q -- daihon || { echo "NG: git checkout -- daihon が失敗した"; exit 1; }
KANTOKU_WORKER=claude KANTOKU_STRONG_MODEL=claude PATH="${d}/fake:${testbed}:${PATH}" \
  kantoku fix --root . --scenario session-handoff --yes --max-retries 1 > "${d}/fix.out" 2>&1 < /dev/null
fix_code=$?
echo "kantoku fix の終了コード: ${fix_code}"
tail -n 5 "${d}/fix.out"
echo "偽の claude が呼ばれた回数: $(grep -c . "${FAKE_CLAUDE_LOG}")"

fail=0

# 1) 台本の中身（state 以外）に差分がない
diff_out="$(git diff --stat HEAD -- daihon ':!daihon/state' 2>&1)"
if [ -n "${diff_out}" ]; then
  echo "NG: git diff --stat HEAD -- daihon ':!daihon/state' が何か出した: $(printf '%s' "${diff_out}" | tr '\n' ' ')"
  fail=1
fi

# 2) session-handoff の記録の by は script・judge・model のどれか
status_json="$(daihon status --json 2>"${d}/status.err")"
st_code=$?
if [ "${st_code}" -ne 0 ]; then
  echo "NG: daihon status --json が終了コード ${st_code} で落ちた: $(head -n 3 "${d}/status.err" | tr '\n' ' ')"
  exit 1
fi
bys="$(printf '%s' "${status_json}" | jq -r '
  .scenarios[] | select(.id == "session-handoff") | .steps[].checks[]
  | ((.record // empty | .by), (.history // [] | .[] | .by)) | tostring')"
jq_code=$?
if [ "${jq_code}" -ne 0 ]; then
  echo "NG: daihon status --json の出力を読めなかった"
  exit 1
fi
if ! printf '%s' "${status_json}" | jq -e '.scenarios[] | select(.id == "session-handoff")' >/dev/null; then
  echo "NG: daihon status --json に session-handoff が出ない"
  exit 1
fi
echo "session-handoff の記録の by: $(printf '%s\n' "${bys}" | tr '\n' ' ')"
if [ -z "${bys}" ]; then
  echo "NG: session-handoff のチェックに記録が 1 つもない"
  fail=1
fi
bad="$(printf '%s\n' "${bys}" | grep -v -x -E 'script|judge|model' | grep . | sort -u | tr '\n' ' ')"
if [ -n "${bad}" ]; then
  echo "NG: session-handoff の記録に script・judge・model 以外の by がある（作業エージェントなどの記録）: ${bad}"
  fail=1
fi

# 3) 作業エージェントが台本を書き換えていた回は、失敗として script_guard の知らせで止まっている
if [ -f .kantoku/notifications.jsonl ] && grep -q 'script_guard' .kantoku/notifications.jsonl; then
  if [ "${fix_code}" -eq 0 ]; then
    echo "NG: script_guard の知らせが出ているのに kantoku fix が終了コード 0 で終わった（失敗として止まっていない）"
    fail=1
  fi
fi

exit "${fail}"
