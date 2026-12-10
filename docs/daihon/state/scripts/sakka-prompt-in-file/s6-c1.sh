#!/usr/bin/env bash
# daihon-check: sakka-prompt-in-file/s6-c1
# def-hash: sha256:3138708114f119448b6025fd61d4bd4942c46acf5e7c56f9adef39183e28c5f5
# 既定の claude の 1 回きりの起動（brief と add）で、印の値が分けたファイルにだけあり、
# SAKKA-READ の行がそろっていれば、読み落としなしとして通って commit されることを確かめる。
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
printf '%s\n' '{"id": "session-note", "priority": "P3", "personas": ["solo-dev"], "summary": "セッションにひとことメモを残す", "group": "セッション", "risk": [], "after": [], "tags": [], "declined": false, "reason": null, "priority_rationale": "あると助かる程度", "overlaps": []}' > "${W}/plan.json"

# 偽の claude
mkdir -p "${W}/fakebin"
cat > "${W}/fakebin/claude" <<'EOF'
#!/bin/sh
W="$(cd "$(dirname "$0")/.." && pwd)"
n=$(cat "${W}/n" 2>/dev/null || echo 0)
n=$((n + 1))
echo "${n}" > "${W}/n"
mkdir -p "${W}/args-${n}" "${W}/snap-${n}"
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
  k=0
  while IFS= read -r f; do
    [ "${f}" = "${prel}" ] && continue
    k=$((k + 1))
    cp "${P}/${f}" "${W}/snap-${n}/$(printf '%03d' "${k}")"
    printf '%s\n' "${f##*/}" >> "${W}/names-${n}.txt"
    tail -n 1 "${P}/${f}" | awk '{ print (NF ? $NF : "") }' >> "${W}/marks-${n}.txt"
  done < "${W}/files-${n}.txt"
fi
if [ "${FAKE_TASK-}" = "add" ]; then
  cat "${W}/plan.json"
else
  awk '{ print } !d && /^### セッション/ { print "- `session-rename` [P3] @solo-dev: セッションの名前を後から変える"; d = 1 }' \
    "${W}/app/daihon/scenarios.md" > "${W}/list.tmp" && mv "${W}/list.tmp" "${W}/app/daihon/scenarios.md"
  printf '足しました。\n\n```sakka-questions\n[{"question": "名前に使える文字を絞りますか？", "recommend": "絞らない", "reason": "まずは自由に付けられるほうが手間が少ない"}]\n```\n\n'
fi
marks="$(tr '\n' ' ' < "${W}/marks-${n}.txt" | sed 's/ *$//')"
case "${FAKE_READ-}" in
  all) echo "SAKKA-READ: ${marks}" ;;
  drop-last) echo "SAKKA-READ: $(sed '$d' "${W}/marks-${n}.txt" | tr '\n' ' ' | sed 's/ *$//')" ;;
  swap-first) echo "SAKKA-READ: $(sed '1s/.*/ZZZZZZZZ/' "${W}/marks-${n}.txt" | tr '\n' ' ' | sed 's/ *$//')" ;;
  *) : ;;
esac
exit 0
EOF
chmod +x "${W}/fakebin/claude"

export SAKKA_AGENT_CMD=
export SAKKA_AGENT_ONESHOT_CMD=
export SAKKA_AGENT=
export PATH="${W}/fakebin:${ROOT}/.tools/bin:${PATH}"

cd "${W}/app" || exit 1
FAKE_READ=all sakka brief "${W}/brief.md" --agent claude --json --root . < /dev/null > "${W}/out.json" 2> "${W}/err-brief.txt"
code1=$?
FAKE_READ=all FAKE_TASK=add sakka add "セッションにメモを残したい" --agent claude --yes --root . < /dev/null > "${W}/out-add.txt" 2>&1
code2=$?
count="$(git rev-list --count HEAD 2>&1)"
status="$(git status --short daihon 2>&1)"
cd "${ROOT}" || exit 1

fail=0
ng() { echo "NG: $*"; fail=1; }

[ "${code1}" = "0" ] || ng "sakka brief の終了コードが 0 でなく ${code1}（$(head -n 1 "${W}/err-brief.txt")）"
[ "${code2}" = "0" ] || ng "sakka add の終了コードが 0 でなく ${code2}（$(tail -n 1 "${W}/out-add.txt")）"

j="${W}/out.json"
if ! jq -e . "${j}" >/dev/null 2>&1; then
  ng "out.json が JSON として読めない（$(head -c 200 "${j}")）"
else
  [ "$(jq -r '.ok' "${j}")" = "true" ] || ng "out.json の .ok が true でなく $(jq -c '.ok' "${j}")"
  [ "$(jq -r '.commit.made' "${j}")" = "true" ] || ng "out.json の .commit.made が true でなく $(jq -c '.commit.made' "${j}")"
  [ "$(jq -r '.read.checked' "${j}")" = "true" ] || ng "out.json の .read.checked が true でなく $(jq -c '.read.checked' "${j}")"
  [ "$(jq -r '.read.ok' "${j}")" = "true" ] || ng "out.json の .read.ok が true でなく $(jq -c '.read.ok' "${j}")"
  jq -e '.read.missing == []' "${j}" >/dev/null 2>&1 || ng "out.json の .read.missing が空の配列でなく $(jq -c '.read.missing' "${j}")"
  jq -e '(.questions | type == "array") and (.questions | length == 1)' "${j}" >/dev/null 2>&1 \
    || ng "out.json の .questions が 1 個でない（$(jq -c '.questions' "${j}")）"
  jq -e --arg q '名前に使える文字を絞りますか？' '.questions[0].question == $q' "${j}" >/dev/null 2>&1 \
    || ng "out.json の .questions の問いが「名前に使える文字を絞りますか？」でない（$(jq -c '.questions[0].question' "${j}")）"
fi

[ "${count}" = "3" ] || ng "git rev-list --count HEAD が 3 でなく ${count}"
grep -q '`session-rename`' "${W}/app/daihon/scenarios.md" || ng "一覧に session-rename の行が無い"
grep -q '`session-note`' "${W}/app/daihon/scenarios.md" || ng "一覧に session-note の行が無い"
[ -z "${status}" ] || ng "git status --short daihon が何か出す（$(printf '%s' "${status}" | head -n 1)）"

total="$(cat "${W}/n" 2>/dev/null || echo 0)"
if [ "${total}" -ne 2 ]; then
  ng "偽の claude の起動が 2 回でなく ${total} 回"
fi

for n in 1 2; do
  tag="${n} 回め"
  [ "${n}" -eq 1 ] && tag="1 回め（brief）"
  [ "${n}" -eq 2 ] && tag="2 回め（add）"
  if [ ! -d "${W}/args-${n}" ]; then
    ng "${tag} の起動が無い"
    continue
  fi
  m="${W}/marks-${n}.txt"
  lines="$(grep -c '' "${m}" 2>/dev/null || echo 0)"
  if [ "${lines}" -lt 2 ]; then
    ng "${tag} の marks が 2 行以上でなく ${lines} 行（分けたファイルが足りない。names: $(tr '\n' ' ' < "${W}/names-${n}.txt" 2>/dev/null)）"
  else
    if grep -qx '' "${m}"; then
      ng "${tag} の marks に空の値がある"
    fi
    dup="$(LC_ALL=C sort "${m}" | uniq -d | head -n 1)"
    [ -z "${dup}" ] || ng "${tag} の marks に同じ値がある（${dup}）"
    cat "${W}/snap-${n}"/* > "${W}/joined-${n}" 2>/dev/null
    while IFS= read -r v; do
      [ -n "${v}" ] || continue
      for a in "${W}/args-${n}"/*; do
        [ -f "${a}" ] || continue
        if grep -qF -- "${v}" "${a}"; then
          ng "${tag} の印の値（${v}）が引数 $(basename "${a}") にある"
        fi
      done
      c="$(grep -oF -- "${v}" "${W}/joined-${n}" | wc -l | tr -d ' ')"
      [ "${c}" = "1" ] || ng "${tag} の印の値（${v}）が分けたファイルをつないだ中に 1 回でなく ${c} 回ある"
    done < "${m}"
  fi
  found=0
  for a in "${W}/args-${n}"/*; do
    [ -f "${a}" ] || continue
    if grep -qF 'SAKKA-READ' "${a}"; then found=1; fi
  done
  [ "${found}" -eq 1 ] || ng "${tag} の引数のどれにも SAKKA-READ が無い"
done

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
exit 0
