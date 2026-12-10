#!/usr/bin/env bash
# daihon-check: sakka-prompt-in-file/s4-c2
# def-hash: sha256:98b1f95d994288e8157c0fef5178846784b5e4310a1a681a309b95501ee5d397
# Sakka が途中で kill されて指示のファイルが残っても、次の write・brief は止まらず、
# 自動の commit に .daihon/ の下が入らず、残ったファイルは次の回までに消えることを確かめる。
set -u

ROOT="$(pwd)"
[ -x "${ROOT}/.tools/bin/sakka" ] || { echo "sakka の実行ファイルが無い（.tools/bin/sakka）" >&2; exit 77; }
command -v git >/dev/null 2>&1 || { echo "git が無い" >&2; exit 77; }
[ -d "${ROOT}/Daihon/examples/v2" ] || { echo "Daihon/examples/v2 が無い" >&2; exit 77; }

W="$(mktemp -d)"
S=""
cleanup() {
  if [ -n "${S}" ]; then kill -9 "${S}" 2>/dev/null; fi
  if [ -f "${W}/agent-pid" ]; then kill -9 "$(cat "${W}/agent-pid")" 2>/dev/null; fi
  rm -rf "${W}"
}
trap cleanup EXIT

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

printf '## やってほしいこと\n\nセッションの名前を後から変えられるようにしてほしい。\n' > "${W}/brief.md"

# 偽の claude
mkdir -p "${W}/fakebin"
cat > "${W}/fakebin/claude" <<'EOF'
#!/bin/sh
W="$(cd "$(dirname "$0")/.." && pwd -P)"
app="${W}/app"
pdir="${app}/.daihon/sakka/prompts"
case "${FAKE_ROLE-}" in
  hang)
    if [ -d "${pdir}" ]; then
      find "${pdir}" -type f > "${W}/left-files"
    else
      : > "${W}/left-files"
    fi
    echo $$ > "${W}/agent-pid"
    printf '%s\n' "${SAKKA_PROMPT_FILE-}" > "${W}/left-path.tmp"
    mv "${W}/left-path.tmp" "${W}/left-path"
    exec sleep 120
    ;;
  noop)
    exit 0
    ;;
esac
# 全文のファイルの場所（実の場所にそろえる）
pf="${SAKKA_PROMPT_FILE-}"
case "${pf}" in
  /*) : ;;
  ?*) pf="$(pwd -P)/${pf}" ;;
esac
pfc=""
if [ -n "${pf}" ] && [ -d "$(dirname "${pf}")" ]; then
  pfc="$(cd "$(dirname "${pf}")" && pwd -P)/$(basename "${pf}")"
fi
list="${app}/daihon/scenarios.md"
awk '
  { print }
  !done && $0 ~ /^### セッション/ {
    print "- `session-rename` [P3] @solo-dev: セッションの名前を後から変える"
    done = 1
  }
' "${list}" > "${W}/list.tmp" && mv "${W}/list.tmp" "${list}"
marks=""
if [ -d "${pdir}" ]; then
  for f in $(find "${pdir}" -type f | LC_ALL=C sort); do
    [ "${f}" = "${pfc}" ] && continue
    m="$(tail -n 1 "${f}" | awk '{ print $NF }')"
    if [ -z "${marks}" ]; then marks="${m}"; else marks="${marks} ${m}"; fi
  done
fi
echo "書きました。"
echo "SAKKA-READ: ${marks}"
exit 0
EOF
chmod +x "${W}/fakebin/claude"

Wp="$(cd "${W}" && pwd -P)"
appp="${Wp}/app"
# 場所を、写しの実の場所の形にそろえる（相対なら写しから見た場所とする）
canon() {
  p="$1"
  case "${p}" in
    /*) : ;;
    ./*) p="${appp}/${p#./}" ;;
    ?*) p="${appp}/${p}" ;;
  esac
  case "${p}" in
    "${W}/"*) p="${Wp}/${p#"${W}/"}" ;;
  esac
  case "${p}" in
    /var/*) [ -d /private/var ] && p="/private${p}" ;;
  esac
  printf '%s\n' "${p}"
}

export SAKKA_AGENT_CMD= SAKKA_AGENT_ONESHOT_CMD= SAKKA_AGENT=
PP="${W}/fakebin:${ROOT}/.tools/bin:${PATH}"
cd "${W}/app" || exit 1

# 1 回め: 途中で止める
FAKE_ROLE=hang PATH="${PP}" sakka brief "${W}/brief.md" --agent claude --json --root . > /dev/null 2>&1 < /dev/null &
S=$!
i=0
while [ ! -f "${W}/left-path" ] && [ "${i}" -lt 300 ]; do
  sleep 0.1
  i=$((i + 1))
done
kill -9 "${S}" 2>/dev/null
wait "${S}" 2>/dev/null
S=""
if [ -f "${W}/agent-pid" ]; then
  kill -9 "$(cat "${W}/agent-pid")" 2>/dev/null
fi

fail=0
ng() { echo "NG: $*"; fail=1; }

if [ ! -f "${W}/left-path" ]; then
  echo "NG: 30 秒待っても偽の claude（hang）が left-path を書かない（起動していない）"
  exit 1
fi

# 止めた直後に在るかを控える
nleft=0
missing_after_kill=""
: > "${W}/left-canon"
while IFS= read -r f; do
  [ -n "${f}" ] || continue
  nleft=$((nleft + 1))
  canon "${f}" >> "${W}/left-canon"
  [ -e "${f}" ] || missing_after_kill="${f}"
done < "${W}/left-files"

lp="$(head -n 1 "${W}/left-path")"
lpc="$(canon "${lp}")"

# 続けた 2 回
FAKE_ROLE=noop PATH="${PP}" sakka write --agent claude --no-commit --root . < /dev/null > "${W}/write.out" 2>&1
echo "exit=$?" > "${W}/exit-write.txt"
PATH="${PP}" sakka brief "${W}/brief.md" --agent claude --json --root . > "${W}/out.json" 2> "${W}/brief.err" < /dev/null
echo "exit=$?" > "${W}/exit-brief.txt"
git show --name-only --format= HEAD > "${W}/head.txt" 2>&1
git ls-files .daihon > "${W}/ls.txt" 2>&1
cd "${ROOT}" || exit 1

# left-path は写しの .daihon/sakka/prompts/ の下
case "${lpc}" in
  "${appp}/.daihon/sakka/prompts/"?*) : ;;
  *) ng "left-path（SAKKA_PROMPT_FILE）が写しの .daihon/sakka/prompts/ の下を指さない（値: ${lp}）" ;;
esac

# left-files は 3 行以上でその値を含む
[ "${nleft}" -ge 3 ] || ng "left-files が 3 行以上でなく ${nleft} 行"
grep -Fqx -- "${lpc}" "${W}/left-canon" || ng "left-files に left-path の値（${lp}）が無い"

# 止めた直後は全部在った
[ -z "${missing_after_kill}" ] || ng "止めた直後に left-files のファイルが無かった（${missing_after_kill#"${Wp}/"}）"

# 続けた 2 回は exit=0
ew="$(cat "${W}/exit-write.txt")"
eb="$(cat "${W}/exit-brief.txt")"
[ "${ew}" = "exit=0" ] || ng "続けた sakka write が ${ew}（$(head -n 1 "${W}/write.out")）"
[ "${eb}" = "exit=0" ] || ng "続けた sakka brief が ${eb}（$(grep -v '^[[:space:]]*$' "${W}/brief.err" | head -n 1)）"

# HEAD の変えたファイル
grep -qx 'daihon/scenarios.md' "${W}/head.txt" || ng "HEAD の変えたファイルに daihon/scenarios.md が無い（$(tr '\n' ' ' < "${W}/head.txt")）"
if grep -q '^\.daihon/' "${W}/head.txt"; then
  ng "HEAD の変えたファイルに .daihon/ で始まるものがある（$(grep '^\.daihon/' "${W}/head.txt" | head -n 1)）"
fi
[ -s "${W}/ls.txt" ] && ng "git ls-files .daihon の出力が空でない（$(head -n 1 "${W}/ls.txt")）"

# 2 回のあと、left-files のファイルはどれも無い
while IFS= read -r f; do
  [ -n "${f}" ] || continue
  if [ -e "${f}" ]; then
    ng "2 回のあとも left-files のファイルが残っている（${f#"${Wp}/"}）"
    break
  fi
done < "${W}/left-files"

# prompts の下に何も無い
if [ -d "${W}/app/.daihon/sakka/prompts" ]; then
  left="$(find "${W}/app/.daihon/sakka/prompts" -mindepth 1 | head -n 1)"
  [ -n "${left}" ] && ng "2 回のあと .daihon/sakka/prompts の下に残っている（${left#"${W}/app/"}）"
fi

[ "${fail}" -eq 0 ] || exit 1
exit 0
