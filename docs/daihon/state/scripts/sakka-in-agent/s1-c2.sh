#!/usr/bin/env bash
# daihon-check: sakka-in-agent/s1-c2
# def-hash: sha256:62f407450ca233198baf00e7695b996d734c76120dab02400c80199a992d39c7
# sakka brief --json の commit・問答の記録の場所と、HEAD の中身・.daihon が git に入らないことを確かめる（代役のエージェントを使う）

if [ -n "${DAIHON_AGENT:-}" ]; then
  echo "目印 DAIHON_AGENT のあるシェルでは、s1-c1 と同じ目印の無いシェルの準備ができない"
  exit 77
fi

if ! command -v jq >/dev/null 2>&1; then
  echo "jq が無いので確かめられない"
  exit 77
fi

ROOT="$(pwd)"
if [ ! -x "${ROOT}/.tools/bin/sakka" ]; then
  echo "NG: ${ROOT}/.tools/bin/sakka が無い"
  exit 1
fi

W="$(mktemp -d)"
trap 'rm -rf "${W}"' EXIT

cp -R "${ROOT}/Daihon/examples/v2" "${W}/app" || { echo "NG: 見本を写せない"; exit 1; }
cd "${W}/app" || { echo "NG: 写しに入れない"; exit 1; }
git init -q && git add -A && git -c user.name=sakka-test -c user.email=sakka-test@example.invalid commit -qm base \
  || { echo "NG: 写しの git の準備に失敗"; exit 1; }
APP="$(pwd -P)"

cat > "${W}/brief.md" <<'EOF'
## やってほしいこと
目印の依頼: rename-7d3
EOF

Q1='名前に使える文字を絞りますか？'
Q2='一覧に古い名前も出しますか？'
R1='絞らない'
R2='出さない'
E1='まずは自由に付けられるほうが手間が少ない'
E2='一覧が長くなるのを避けたい'

cat > "${W}/agent.sh" <<EOF
cp "\${SAKKA_PROMPT_FILE}" "${W}/prompt.txt"
printf '%s\n' "\${DAIHON_AGENT:-}" > "${W}/mark.txt"
awk '{ print } /^### セッション\$/ { print "- \`session-rename\` [P3] @solo-dev: セッションの名前を後から変える" }' daihon/scenarios.md > daihon/scenarios.md.tmp && mv daihon/scenarios.md.tmp daihon/scenarios.md
cat <<'OUT'
足しました。

\`\`\`sakka-questions
[
  {"question": "${Q1}", "recommend": "${R1}", "reason": "${E1}"},
  {"question": "${Q2}", "recommend": "${R2}", "reason": "${E2}"}
]
\`\`\`
OUT
EOF

SAKKA_AGENT_ONESHOT_CMD="sh ${W}/agent.sh" PATH="${ROOT}/.tools/bin:${PATH}" sakka brief "${W}/brief.md" --json --root . > "${W}/out.json" 2> "${W}/err.txt"
code=$?
echo "exit=${code}"

head_id="$(git rev-parse HEAD)"
git show --name-only --format=%s HEAD > "${W}/show.txt"
git ls-files .daihon > "${W}/ls.txt"

fail=0
ng() { echo "NG: $1"; fail=1; }

J="${W}/out.json"
if ! jq -e . "${J}" >/dev/null 2>&1; then
  ng "sakka brief の出力が JSON として読めない（exit=${code}）: $(head -c 300 "${W}/err.txt" | tr '\n' ' ')"
else
  jq -e '.commit.made == true' "${J}" >/dev/null || ng ".commit.made が true でない"
  jq -e --arg h "${head_id}" '.commit.id == $h' "${J}" >/dev/null \
    || ng ".commit.id（$(jq -r '.commit.id' "${J}")）が git rev-parse HEAD（${head_id}）と同じでない"

  sdir="$(jq -r '.session_dir // empty | strings' "${J}")"
  if [ -z "${sdir}" ]; then
    ng ".session_dir が無い"
  else
    case "${sdir}" in
      /*) sabs="${sdir}" ;;
      *) sabs="${APP}/${sdir}" ;;
    esac
    if [ ! -d "${sabs}" ]; then
      ng ".session_dir（${sdir}）がフォルダでない"
    else
      sreal="$(cd "${sabs}" && pwd -P)"
      case "${sreal}" in
        "${APP}/.daihon/"?*) : ;;
        *) ng ".session_dir（${sdir}）が写しの .daihon/ の下のフォルダを指していない" ;;
      esac
      grep -rqF '目印の依頼: rename-7d3' "${sabs}" || ng ".session_dir の下のファイルに「目印の依頼: rename-7d3」が無い"
      grep -rqF "${Q1}" "${sabs}" || ng ".session_dir の下のファイルに「${Q1}」が無い"
    fi
  fi
fi

subject="$(head -n 1 "${W}/show.txt")"
case "${subject}" in
  sakka:*) : ;;
  *) ng "HEAD の題が sakka: で始まらない（${subject}）" ;;
esac

files="$(tail -n +2 "${W}/show.txt" | sed '/^$/d')"
printf '%s\n' "${files}" | grep -qxF 'daihon/scenarios.md' || ng "HEAD の変えたファイルに daihon/scenarios.md が無い"
others="$(printf '%s\n' "${files}" | sed '/^$/d' | grep -v '^daihon/' | grep -vxF '.gitignore' | tr '\n' ' ')"
[ -z "${others}" ] || ng "HEAD に daihon/ の外の .gitignore 以外のファイルがある（${others}）"

if [ -s "${W}/ls.txt" ]; then
  ng "git ls-files .daihon の出力が空でない（$(head -n 3 "${W}/ls.txt" | tr '\n' ' ')）"
fi

exit "${fail}"
