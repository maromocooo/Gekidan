#!/usr/bin/env bash
# daihon-check: sakka-prompt-in-file/s4-c1
# def-hash: sha256:3d06b9d541e65692b6896835eebf82e8221cceca98f3f3c5f0d7f4295d2f1bbb
# 指示のファイルの置き場（.daihon/sakka/prompts/）が、書いている印・sakka sessions・形式チェック・自動の commit とぶつからないことを確かめる。
set -u

ROOT="$(pwd)"
for t in sakka daihon; do
  if [ ! -x "${ROOT}/.tools/bin/${t}" ]; then
    echo "${t} の実行ファイルが無い（.tools/bin/${t}）" >&2
    exit 77
  fi
done
for t in git jq; do
  command -v "${t}" >/dev/null 2>&1 || { echo "${t} が無い" >&2; exit 77; }
done
[ -d "${ROOT}/Daihon/examples/v2" ] || { echo "Daihon/examples/v2 が無い" >&2; exit 77; }

W="$(mktemp -d)"
trap 'rm -rf "${W}"' EXIT

export GIT_AUTHOR_NAME=tester GIT_AUTHOR_EMAIL=tester@example.invalid
export GIT_COMMITTER_NAME=tester GIT_COMMITTER_EMAIL=tester@example.invalid

# ふくらませない見本の写し（commit を 1 つ）
cp -R "${ROOT}/Daihon/examples/v2" "${W}/app" || { echo "NG: 見本を写せない"; exit 1; }
(
  cd "${W}/app" &&
  git init -q &&
  git add -A &&
  git commit -q -m init
) || { echo "NG: 写しで git の commit を作れない"; exit 1; }
grep -q '^### セッション' "${W}/app/daihon/scenarios.md" || { echo "NG: 写しの一覧に ### セッション の行が無い"; exit 1; }

# 控え: 警告の件数
( cd "${W}/app" && PATH="${ROOT}/.tools/bin:${PATH}" daihon validate --json ) > "${W}/v0.json" 2>/dev/null
warn0="$(jq -r '.warnings' "${W}/v0.json" 2>/dev/null)"
case "${warn0}" in
  ''|*[!0-9]*) echo "NG: 起動前の daihon validate の警告の件数を読めない"; exit 1 ;;
esac

# 偽の claude
mkdir -p "${W}/fakebin"
cat > "${W}/fakebin/claude" <<'EOF'
#!/bin/sh
W="$(cd "$(dirname "$0")/.." && pwd)"
app="${W}/app"
if [ -e "${app}/.kantoku/sakka-writing.json" ]; then
  echo "writing-mark=present" > "${W}/seen.txt"
else
  echo "writing-mark=absent" > "${W}/seen.txt"
fi
echo "SAKKA_PROMPT_FILE=${SAKKA_PROMPT_FILE-}" >> "${W}/seen.txt"
if [ -d "${app}/.daihon/sakka/prompts" ]; then
  find "${app}/.daihon/sakka/prompts" -type f | wc -l | tr -d ' ' > "${W}/count.txt"
else
  echo 0 > "${W}/count.txt"
fi
list="${app}/daihon/scenarios.md"
awk '
  { print }
  !done && $0 ~ /^### セッション/ {
    print "- `session-rename` [P3] @solo-dev: セッションの名前を後から変える"
    done = 1
  }
' "${list}" > "${W}/list.tmp" && mv "${W}/list.tmp" "${list}"
exit 0
EOF
chmod +x "${W}/fakebin/claude"

printf '## やってほしいこと\n\nセッションの名前を後から変えられるようにしてほしい。\n' > "${W}/brief.md"

export SAKKA_AGENT_ONESHOT_CMD=
cd "${W}/app" || exit 1
PATH="${W}/fakebin:${ROOT}/.tools/bin:${PATH}" sakka brief "${W}/brief.md" --agent claude --json --root . > "${W}/out.json" 2> "${W}/err.txt" < /dev/null
code=$?
PATH="${ROOT}/.tools/bin:${PATH}" sakka sessions --json --root . > "${W}/sessions.json" 2>/dev/null
PATH="${ROOT}/.tools/bin:${PATH}" daihon validate --json > "${W}/v1.json" 2>/dev/null
git show --name-only --format= HEAD > "${W}/head.txt" 2>&1
git ls-files .daihon > "${W}/ls.txt" 2>&1
cd "${ROOT}" || exit 1

fail=0
ng() { echo "NG: $*"; fail=1; }

if [ ! -f "${W}/seen.txt" ]; then
  echo "NG: 偽の claude が起動していない（sakka brief の終了コード ${code}: $(head -n 1 "${W}/err.txt")）"
  exit 1
fi

# seen.txt: 印が在った
grep -qx 'writing-mark=present' "${W}/seen.txt" || ng "起動されたときに .kantoku/sakka-writing.json が無かった"

# seen.txt: 写しの .daihon/sakka/prompts/ の下のファイルの場所
pf="$(sed -n 's/^SAKKA_PROMPT_FILE=//p' "${W}/seen.txt")"
appp="$(cd "${W}/app" && pwd -P)"
case "${pf}" in
  "${W}/app/.daihon/sakka/prompts/"?*|"${appp}/.daihon/sakka/prompts/"?*|.daihon/sakka/prompts/?*|./.daihon/sakka/prompts/?*) : ;;
  *) ng "SAKKA_PROMPT_FILE が写しの .daihon/sakka/prompts/ の下を指さない（値: ${pf}）" ;;
esac

# 書いている印は終わったあと無い
[ -e "${W}/app/.kantoku/sakka-writing.json" ] && ng "終わったあとも .kantoku/sakka-writing.json が在る"

# sessions は 1 個で、session が out.json と同じ
sid="$(jq -r '.session // empty' "${W}/out.json" 2>/dev/null)"
nsess="$(jq -r '.sessions | length' "${W}/sessions.json" 2>/dev/null)"
if [ "${nsess}" != "1" ]; then
  ng "sakka sessions --json の .sessions が 1 個でなく ${nsess:-読めない} 個"
else
  s0="$(jq -r '.sessions[0].session // empty' "${W}/sessions.json")"
  if [ -z "${sid}" ] || [ "${s0}" != "${sid}" ]; then
    ng "sakka sessions の session（${s0}）が out.json の .session（${sid}）と同じでない"
  fi
fi

# 形式チェック: エラー 0、警告は控えと同じ
err1="$(jq -r '.errors' "${W}/v1.json" 2>/dev/null)"
warn1="$(jq -r '.warnings' "${W}/v1.json" 2>/dev/null)"
[ "${err1}" = "0" ] || ng "daihon validate のエラーが 0 でなく ${err1:-読めない} 件"
[ "${warn1}" = "${warn0}" ] || ng "daihon validate の警告が ${warn1:-読めない} 件で、控え（${warn0} 件）と違う"

# HEAD と ls-files
if grep -q '^\.daihon/' "${W}/head.txt"; then
  ng "HEAD の変えたファイルに .daihon/ で始まるものがある（$(grep '^\.daihon/' "${W}/head.txt" | head -n 1)）"
fi
if [ -s "${W}/ls.txt" ]; then
  ng "git ls-files .daihon の出力が空でない（$(head -n 1 "${W}/ls.txt")）"
fi

# count.txt は 3 以上
cnt="$(tr -d ' \n' < "${W}/count.txt" 2>/dev/null)"
case "${cnt}" in
  ''|*[!0-9]*) ng "count.txt の数を読めない（${cnt}）" ;;
  *) [ "${cnt}" -ge 3 ] || ng "起動されたときの .daihon/sakka/prompts/ の下のファイルが 3 以上でなく ${cnt} 個" ;;
esac

# 何も残っていない
if [ -d "${W}/app/.daihon/sakka/prompts" ]; then
  left="$(find "${W}/app/.daihon/sakka/prompts" -mindepth 1 | head -n 1)"
  [ -n "${left}" ] && ng "終わったあと .daihon/sakka/prompts の下に残っている（${left#"${W}/app/"}）"
fi

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
exit 0
