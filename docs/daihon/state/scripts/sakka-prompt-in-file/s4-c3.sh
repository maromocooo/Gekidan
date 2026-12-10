#!/usr/bin/env bash
# daihon-check: sakka-prompt-in-file/s4-c3
# def-hash: sha256:4fe6d13c9cb02786d0445b885faf48766af1d88bcf920424dfd1efaeeebceca1
# 1 つ目の sakka brief がエージェントを動かしているあいだに 2 つ目の sakka write が走っても、
# 1 つ目の指示のファイルは消されず、1 つ目が終わったあとは prompts の下に何も残らないことを確かめる。
set -u

ROOT="$(pwd)"
[ -x "${ROOT}/.tools/bin/sakka" ] || { echo "sakka の実行ファイルが無い（.tools/bin/sakka）" >&2; exit 77; }
command -v git >/dev/null 2>&1 || { echo "git が無い" >&2; exit 77; }
[ -d "${ROOT}/Daihon/examples/v2" ] || { echo "Daihon/examples/v2 が無い" >&2; exit 77; }

W="$(mktemp -d)"
A=""
cleanup() {
  if [ -n "${A}" ]; then kill -9 "${A}" 2>/dev/null; fi
  if [ -f "${W}/agent-pid" ]; then kill -9 "$(cat "${W}/agent-pid")" 2>/dev/null; fi
  if [ -f "${W}/wait-pid" ]; then kill -9 "$(cat "${W}/wait-pid")" 2>/dev/null; fi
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

printf '## やってほしいこと\n\nセッションの名前を後から変えられるようにしてほしい。\n' > "${W}/brief.md"

# 偽の claude（s4-c2 と同じ動きに wait を足したもの）
mkdir -p "${W}/fakebin"
cat > "${W}/fakebin/claude" <<'EOF'
#!/bin/sh
W="$(cd "$(dirname "$0")/.." && pwd -P)"
app="${W}/app"
pdir="${app}/.daihon/sakka/prompts"
case "${FAKE_ROLE-}" in
  wait)
    echo $$ > "${W}/wait-pid"
    if [ -d "${pdir}" ]; then
      find "${pdir}" -type f > "${W}/a-files"
    else
      : > "${W}/a-files"
    fi
    printf '%s\n' "${SAKKA_PROMPT_FILE-}" > "${W}/a-path.tmp"
    mv "${W}/a-path.tmp" "${W}/a-path"
    i=0
    while [ ! -e "${W}/go" ] && [ "${i}" -lt 600 ]; do
      sleep 0.1
      i=$((i + 1))
    done
    ok=1
    n=0
    while IFS= read -r f; do
      [ -n "${f}" ] || continue
      n=$((n + 1))
      [ -s "${f}" ] || ok=0
    done < "${W}/a-files"
    [ "${n}" -gt 0 ] || ok=0
    if [ "${ok}" -eq 1 ]; then
      echo present > "${W}/a-seen"
    else
      echo absent > "${W}/a-seen"
    fi
    exit 0
    ;;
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

# 1 つ目: 偽の claude が go を待つ
FAKE_ROLE=wait PATH="${PP}" sakka brief "${W}/brief.md" --agent claude --json --no-commit --root . > /dev/null 2>&1 < /dev/null &
A=$!
i=0
while [ ! -f "${W}/a-path" ] && [ "${i}" -lt 300 ]; do
  sleep 0.1
  i=$((i + 1))
done
apath_seen=0
[ -f "${W}/a-path" ] && apath_seen=1

# そのあいだに 2 つ目を終わりまで
FAKE_ROLE=noop PATH="${PP}" sakka write --agent claude --no-commit --root . < /dev/null > "${W}/write.out" 2>&1
touch "${W}/go"
wait "${A}" 2>/dev/null
A=""
cd "${ROOT}" || exit 1

fail=0
ng() { echo "NG: $*"; fail=1; }

if [ "${apath_seen}" -ne 1 ]; then
  echo "NG: 30 秒待っても偽の claude（wait）が a-path を書かない（起動していない）"
  exit 1
fi

ap="$(head -n 1 "${W}/a-path")"
apc="$(canon "${ap}")"
case "${apc}" in
  "${appp}/.daihon/sakka/prompts/"?*) : ;;
  *) ng "a-path（SAKKA_PROMPT_FILE）が写しの .daihon/sakka/prompts/ の下を指さない（値: ${ap}）" ;;
esac

n=0
: > "${W}/a-canon"
while IFS= read -r f; do
  [ -n "${f}" ] || continue
  n=$((n + 1))
  canon "${f}" >> "${W}/a-canon"
done < "${W}/a-files"
[ "${n}" -ge 3 ] || ng "a-files が 3 行以上でなく ${n} 行"
grep -Fqx -- "${apc}" "${W}/a-canon" || ng "a-files に a-path の値（${ap}）が無い"

seen="$(cat "${W}/a-seen" 2>/dev/null)"
[ "${seen}" = "present" ] || ng "a-seen の中身が present でない（${seen:-無い}。2 つ目の sakka write のあと 1 つ目の指示のファイルが欠けた）"

if [ -d "${W}/app/.daihon/sakka/prompts" ]; then
  left="$(find "${W}/app/.daihon/sakka/prompts" -mindepth 1 | head -n 1)"
  [ -n "${left}" ] && ng "1 つ目が終わったあと .daihon/sakka/prompts の下に残っている（${left#"${W}/app/"}）"
fi

[ "${fail}" -eq 0 ] || exit 1
exit 0
