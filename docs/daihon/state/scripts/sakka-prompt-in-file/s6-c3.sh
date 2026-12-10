#!/usr/bin/env bash
# daihon-check: sakka-prompt-in-file/s6-c3
# def-hash: sha256:d8962acb9e31691570f5b6fe6e46c7596888eafcea09ab6c03a280d64424dd44
# 既定の claude の 1 回きりの brief で、SAKKA-READ の行が無いとき（全部のファイルが読み落とし）と、
# 最初の値が違うとき（最初のファイルだけが読み落とし）に、終了コード 1 で止まり commit しないことを確かめる。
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
head0="$(git rev-parse HEAD)"

# 1 回め: SAKKA-READ の行を出さない
r0="$(runno)"
FAKE_READ=none sakka brief "${W}/brief.md" --agent claude --json --root . < /dev/null > "${W}/out1.json" 2> "${W}/err1.txt"
code1=$?
r1="$(runno)"
git checkout -q -- daihon

# 2 回め: 最初の値を ZZZZZZZZ に替える
FAKE_READ=swap-first sakka brief "${W}/brief.md" --agent claude --json --root . < /dev/null > "${W}/out2.json" 2> "${W}/err2.txt"
code2=$?
r2="$(runno)"
head2="$(git rev-parse HEAD)"
cd "${ROOT}" || exit 1

[ "${r1}" -gt "${r0}" ] || ng "brief（none）で偽の claude が起動していない"
[ "${r2}" -gt "${r1}" ] || ng "brief（swap-first）で偽の claude が起動していない"
[ "${code1}" = "1" ] || ng "brief（none）の終了コードが 1 でなく ${code1}"
[ "${code2}" = "1" ] || ng "brief（swap-first）の終了コードが 1 でなく ${code2}"

check_json() {
  local tag="$1" j="$2"
  if ! jq -e . "${j}" >/dev/null 2>&1; then
    ng "${tag} の JSON が読めない（$(head -c 200 "${j}")）"
    return 1
  fi
  [ "$(jq -r '.ok' "${j}")" = "false" ] || ng "${tag} の .ok が false でなく $(jq -c '.ok' "${j}")"
  [ "$(jq -r '.commit.made' "${j}")" = "false" ] || ng "${tag} の .commit.made が false でなく $(jq -c '.commit.made' "${j}")"
  [ "$(jq -r '.read.ok' "${j}")" = "false" ] || ng "${tag} の .read.ok が false でなく $(jq -c '.read.ok' "${j}")"
  return 0
}

# out1.json: .read.missing が names-<回>.txt の名前と同じものを同じ数だけ持つ（順は問わない）
if check_json "out1.json" "${W}/out1.json"; then
  nf1="${W}/names-${r1}.txt"
  if [ ! -s "${nf1}" ]; then
    ng "brief（none）の回（偽の claude の ${r1} 回め）に分けたファイルが無い（names が空）"
  else
    want1="$(LC_ALL=C sort "${nf1}")"
    got1="$(jq -r '(.read.missing // [])[]' "${W}/out1.json" | LC_ALL=C sort)"
    [ "${got1}" = "${want1}" ] \
      || ng "out1.json の .read.missing が全部のファイルの名前と合わない（$(jq -c '.read.missing' "${W}/out1.json") / 期待: $(tr '\n' ' ' < "${nf1}")）"
  fi
fi

# out2.json: .read.missing がその回の最初の名前 1 つだけ
if check_json "out2.json" "${W}/out2.json"; then
  nf2="${W}/names-${r2}.txt"
  first2="$( [ -f "${nf2}" ] && head -n 1 "${nf2}")"
  if [ -z "${first2}" ]; then
    ng "brief（swap-first）の回（偽の claude の ${r2} 回め）に分けたファイルが無い（names が空）"
  else
    jq -e --arg n "${first2}" '.read.missing == [$n]' "${W}/out2.json" >/dev/null 2>&1 \
      || ng "out2.json の .read.missing が [\"${first2}\"] でなく $(jq -c '.read.missing' "${W}/out2.json")"
  fi
fi

grep -qF '読み落とし' "${W}/err1.txt" || ng "err1.txt に「読み落とし」の行が無い（$(head -n 1 "${W}/err1.txt")）"
grep -qF '読み落とし' "${W}/err2.txt" || ng "err2.txt に「読み落とし」の行が無い（$(head -n 1 "${W}/err2.txt")）"
[ "${head2}" = "${head0}" ] || ng "git rev-parse HEAD が控え（${head0}）と違う（${head2}）"

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
exit 0
