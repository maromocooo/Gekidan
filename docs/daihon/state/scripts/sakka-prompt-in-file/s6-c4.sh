#!/usr/bin/env bash
# daihon-check: sakka-prompt-in-file/s6-c4
# def-hash: sha256:f96db46afac7af62803939b64b2cba9ac4755f5b245833e3a81afeaaf1320a77
# 自分で決めた 1 回きりのテンプレート（SAKKA_AGENT_ONESHOT_CMD）では SAKKA-READ の行が無くても
# 通って commit され（read.checked が false）、既定の claude の対話の起動（write）では
# 引数に SAKKA-READ の頼みが入らないことを確かめる。
set -u

if [ -n "${DAIHON_AGENT:-}" ]; then
  echo "目印 DAIHON_AGENT があるシェルでは確かめられない（目印の無いシェルが要る）"
  exit 77
fi

ROOT="$(pwd)"
if [ ! -x "${ROOT}/.tools/bin/sakka" ]; then
  echo "sakka の実行ファイルが無い（.tools/bin/sakka）" >&2
  exit 77
fi
for c in git jq; do
  command -v "${c}" >/dev/null 2>&1 || { echo "${c} が無い" >&2; exit 77; }
done
[ -d "${ROOT}/Daihon/examples/v2" ] || { echo "Daihon/examples/v2 が無い" >&2; exit 77; }

W="$(mktemp -d)"
trap 'rm -rf "${W}"' EXIT

export GIT_AUTHOR_NAME=tester GIT_AUTHOR_EMAIL=tester@example.invalid
export GIT_COMMITTER_NAME=tester GIT_COMMITTER_EMAIL=tester@example.invalid

# ふくらませない見本の写しと commit 1 つ
cp -R "${ROOT}/Daihon/examples/v2" "${W}/app" || { echo "NG: 見本を写せない"; exit 1; }
(
  cd "${W}/app" &&
  git init -q &&
  git add -A &&
  git commit -q -m init
) || { echo "NG: 写しで git の commit を作れない"; exit 1; }
grep -q '^### セッション' "${W}/app/daihon/scenarios.md" || { echo "NG: 写しの一覧に ### セッション の行が無い"; exit 1; }

printf '## やってほしいこと\n\nセッションの一覧を見やすくしてほしい。\n' > "${W}/brief.md"

# 偽の claude（s6-c1 と同じ）
mkdir -p "${W}/fakebin"
cat > "${W}/fakebin/claude" <<'EOF'
#!/bin/sh
W="$(cd "$(dirname "$0")/.." && pwd)"
n=$(cat "${W}/n" 2>/dev/null || echo 0)
n=$((n + 1))
echo "${n}" > "${W}/n"
mkdir -p "${W}/args-${n}"
i=0
for a in "$@"; do
  i=$((i + 1))
  printf '%s' "${a}" > "${W}/args-${n}/$(printf '%03d' "${i}")"
done
P="${W}/app/.daihon/sakka/prompts"
pf="${SAKKA_PROMPT_FILE-}"
case "${pf}" in
  *.daihon/sakka/prompts/?*) prel="${pf##*.daihon/sakka/prompts/}" ;;
  *) prel="" ;;
esac
: > "${W}/names-${n}.txt"
: > "${W}/marks-${n}.txt"
if [ -d "${P}" ]; then
  ( cd "${P}" && find . -type f | sed 's|^\./||' | LC_ALL=C sort ) > "${W}/files-${n}.txt"
  while IFS= read -r f; do
    [ "${f}" = "${prel}" ] && continue
    printf '%s\n' "${f##*/}" >> "${W}/names-${n}.txt"
    tail -n 1 "${P}/${f}" | awk '{ print (NF ? $NF : "") }' >> "${W}/marks-${n}.txt"
  done < "${W}/files-${n}.txt"
fi
if [ "${FAKE_TASK-}" = "add" ]; then
  cat "${W}/plan.json" 2>/dev/null
else
  awk '{ print } !d && /^### セッション/ { print "- `session-rename` [P3] @solo-dev: セッションの名前を後から変える"; d = 1 }' \
    "${W}/app/daihon/scenarios.md" > "${W}/list.tmp" && mv "${W}/list.tmp" "${W}/app/daihon/scenarios.md"
  printf '足しました。\n\n```sakka-questions\n[{"question": "名前に使える文字を絞りますか？", "recommend": "絞らない", "reason": "まずは自由に付けられるほうが手間が少ない"}]\n```\n\n'
fi
case "${FAKE_READ-}" in
  all) echo "SAKKA-READ: $(tr '\n' ' ' < "${W}/marks-${n}.txt" | sed 's/ *$//')" ;;
  drop-last) echo "SAKKA-READ: $(sed '$d' "${W}/marks-${n}.txt" | tr '\n' ' ' | sed 's/ *$//')" ;;
  swap-first) echo "SAKKA-READ: $(sed '1s/.*/ZZZZZZZZ/' "${W}/marks-${n}.txt" | tr '\n' ' ' | sed 's/ *$//')" ;;
  *) : ;;
esac
exit 0
EOF
chmod +x "${W}/fakebin/claude"

# 代役（SAKKA-READ の行を出さない）
cat > "${W}/agent.sh" <<'EOF'
W="$(cd "$(dirname "$0")" && pwd)"
echo started >> "${W}/agent-started.txt"
awk '{ print } !d && /^### セッション/ { print "- `session-rename` [P3] @solo-dev: セッションの名前を後から変える"; d = 1 }' \
  "${W}/app/daihon/scenarios.md" > "${W}/agent-list.tmp" && mv "${W}/agent-list.tmp" "${W}/app/daihon/scenarios.md"
printf '足しました。\n\n```sakka-questions\n[{"question": "名前に使える文字を絞りますか？", "recommend": "絞らない", "reason": "まずは自由に付けられるほうが手間が少ない"}]\n```\n'
exit 0
EOF

cd "${W}/app" || exit 1
SAKKA_AGENT_ONESHOT_CMD="sh ${W}/agent.sh" PATH="${ROOT}/.tools/bin:${PATH}" \
  sakka brief "${W}/brief.md" --json --root . < /dev/null > "${W}/out.json" 2> "${W}/err-brief.txt"
code1=$?
echo "exit=${code1}"

SAKKA_AGENT_CMD= SAKKA_AGENT_ONESHOT_CMD= SAKKA_AGENT= PATH="${W}/fakebin:${ROOT}/.tools/bin:${PATH}" FAKE_READ=all \
  sakka write --agent claude --no-commit --root . < /dev/null > "${W}/out-write.txt" 2>&1
code2=$?
cd "${ROOT}" || exit 1

fail=0
ng() { echo "NG: $*"; fail=1; }

[ "${code1}" = "0" ] || ng "1 回め（brief）の終了コードが 0 でなく ${code1}（$(head -n 1 "${W}/err-brief.txt")）"

j="${W}/out.json"
if ! jq -e . "${j}" >/dev/null 2>&1; then
  ng "out.json が JSON として読めない（$(head -c 200 "${j}")）"
else
  [ "$(jq -r '.ok' "${j}")" = "true" ] || ng "out.json の .ok が true でなく $(jq -c '.ok' "${j}")"
  [ "$(jq -r '.commit.made' "${j}")" = "true" ] || ng "out.json の .commit.made が true でなく $(jq -c '.commit.made' "${j}")"
  jq -e '.read.checked == false' "${j}" >/dev/null 2>&1 || ng "out.json の .read.checked が false でなく $(jq -c '.read.checked' "${j}")"
fi

if [ ! -d "${W}/args-1" ]; then
  ng "write の回で偽の claude が起動していない（終了コード ${code2}: $(tail -n 1 "${W}/out-write.txt")）"
else
  for a in "${W}/args-1"/*; do
    [ -f "${a}" ] || continue
    if grep -qF 'SAKKA-READ' "${a}"; then
      ng "write の回の引数 $(basename "${a}") に SAKKA-READ がある"
    fi
  done
fi

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
exit 0
