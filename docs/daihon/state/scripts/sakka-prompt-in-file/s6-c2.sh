#!/usr/bin/env bash
# daihon-check: sakka-prompt-in-file/s6-c2
# def-hash: sha256:8879ff5dd6231a08cd86007b0f37b1210e92cb6f370077a9d256651d301aa1b6
# 既定の claude の 1 回きりの起動（brief・answer・add）で、SAKKA-READ の行から最後の値が
# 欠けると、読み落としとして終了コード 1 で止まり、commit も案の書き込みもしないことを確かめる。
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

fail=0
ng() { echo "NG: $*"; fail=1; }
runno() { cat "${W}/n" 2>/dev/null || echo 0; }

cd "${W}/app" || exit 1

# 0 回め: 読み落としなしの brief（commit しない）で S と Q を得る
FAKE_READ=all sakka brief "${W}/brief.md" --agent claude --json --no-commit --root . < /dev/null > "${W}/out0.json" 2> "${W}/err0.txt"
S="$(jq -r '.session // empty' "${W}/out0.json" 2>/dev/null)"
Q="$(jq -r '.questions[0].id // empty' "${W}/out0.json" 2>/dev/null)"
r0="$(runno)"
git checkout -q -- daihon
head0="$(git rev-parse HEAD)"
[ -n "${S}" ] || ng "out0.json に .session が無い（$(head -c 200 "${W}/out0.json")$(head -n 1 "${W}/err0.txt")）"
[ -n "${Q}" ] || ng "out0.json に .questions[0].id が無い（$(jq -c '.questions' "${W}/out0.json" 2>/dev/null)）"

# 1 回め: brief で最後の値を落とす
FAKE_READ=drop-last sakka brief "${W}/brief.md" --agent claude --json --root . < /dev/null > "${W}/out1.json" 2> "${W}/err1.txt"
code1=$?
r1="$(runno)"
had_rename=0
grep -q '`session-rename`' daihon/scenarios.md && had_rename=1
git checkout -q -- daihon

# 2 回め: answer で最後の値を落とす
jq -n --arg id "${Q}" '{answers: [{id: $id, answer: "yes", text: "それで進めてください", by: "owner"}]}' > "${W}/answers.json"
FAKE_READ=drop-last sakka answer "${W}/answers.json" --session "${S}" --agent claude --json --root . < /dev/null > "${W}/out2.json" 2> "${W}/err2.txt"
code2=$?
r2="$(runno)"
git checkout -q -- daihon

# 3 回め: add で最後の値を落とす
FAKE_READ=drop-last FAKE_TASK=add sakka add "セッションにメモを残したい" --agent claude --yes --root . < /dev/null > "${W}/out3.txt" 2>&1
code3=$?
r3="$(runno)"
head3="$(git rev-parse HEAD)"
has_note=0
grep -q '`session-note`' daihon/scenarios.md && has_note=1
cd "${ROOT}" || exit 1

[ "${r1}" -gt "${r0}" ] || ng "brief（drop-last）で偽の claude が起動していない"
[ "${r2}" -gt "${r1}" ] || ng "answer（drop-last）で偽の claude が起動していない"
[ "${r3}" -gt "${r2}" ] || ng "add（drop-last）で偽の claude が起動していない"
[ "${code1}" = "1" ] || ng "brief（drop-last）の終了コードが 1 でなく ${code1}"
[ "${code2}" = "1" ] || ng "answer（drop-last）の終了コードが 1 でなく ${code2}"
[ "${code3}" = "1" ] || ng "add（drop-last）の終了コードが 1 でなく ${code3}"

# 各回の最後のファイルの名前
lastname() {
  local nf="${W}/names-$1.txt"
  [ -f "${nf}" ] && tail -n 1 "${nf}"
}
check_json() {
  local tag="$1" j="$2" r="$3" ln
  if ! jq -e . "${j}" >/dev/null 2>&1; then
    ng "${tag} の JSON が読めない（$(head -c 200 "${j}")）"
    return
  fi
  [ "$(jq -r '.ok' "${j}")" = "false" ] || ng "${tag} の .ok が false でなく $(jq -c '.ok' "${j}")"
  [ "$(jq -r '.commit.made' "${j}")" = "false" ] || ng "${tag} の .commit.made が false でなく $(jq -c '.commit.made' "${j}")"
  [ "$(jq -r '.read.checked' "${j}")" = "true" ] || ng "${tag} の .read.checked が true でなく $(jq -c '.read.checked' "${j}")"
  [ "$(jq -r '.read.ok' "${j}")" = "false" ] || ng "${tag} の .read.ok が false でなく $(jq -c '.read.ok' "${j}")"
  ln="$(lastname "${r}")"
  if [ -z "${ln}" ]; then
    ng "${tag} の回（偽の claude の ${r} 回め）に分けたファイルが無い（names が空）"
  else
    jq -e --arg n "${ln}" '.read.missing == [$n]' "${j}" >/dev/null 2>&1 \
      || ng "${tag} の .read.missing が [\"${ln}\"] でなく $(jq -c '.read.missing' "${j}")"
  fi
}
check_line() {
  local tag="$1" f="$2" r="$3" ln
  ln="$(lastname "${r}")"
  [ -n "${ln}" ] || { ng "${tag} の回の最後のファイルの名前が分からない"; return; }
  grep -F -- "${ln}" "${f}" 2>/dev/null | grep -qF '読み落とし' \
    || ng "${tag} に「読み落とし」と ${ln} がそろって出る行が無い（$(head -n 1 "${f}")）"
}

check_json "out1.json" "${W}/out1.json" "${r1}"
check_json "out2.json" "${W}/out2.json" "${r2}"
[ "${had_rename}" -eq 1 ] || ng "brief（drop-last）のあと、一覧に session-rename の行が無かった"
check_line "err1.txt" "${W}/err1.txt" "${r1}"
check_line "err2.txt" "${W}/err2.txt" "${r2}"
check_line "out3.txt" "${W}/out3.txt" "${r3}"
[ "${has_note}" -eq 0 ] || ng "add（drop-last）のあと、一覧に session-note の行がある"
[ "${head3}" = "${head0}" ] || ng "git rev-parse HEAD が控え（${head0}）と違う（${head3}）"

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
exit 0
