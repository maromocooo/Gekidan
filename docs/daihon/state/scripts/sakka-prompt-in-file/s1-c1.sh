#!/usr/bin/env bash
# daihon-check: sakka-prompt-in-file/s1-c1
# def-hash: sha256:fa1c8a21ea5ff0a9319d1da126137b2e852eeb5b485cc1f29196dda82b290cd9
# 既定の起動（claude・codex・agy の write/add/brief）で、引数は小さく、全文はファイルにあることを確かめる。
set -u

ROOT="$(pwd)"
SAKKA_BIN="${ROOT}/.tools/bin/sakka"
if [ ! -x "${SAKKA_BIN}" ]; then
  echo "sakka の実行ファイルが無い（.tools/bin/sakka）" >&2
  exit 77
fi
if ! command -v git >/dev/null 2>&1; then
  echo "git が無い" >&2
  exit 77
fi

W="$(mktemp -d)"
trap 'rm -rf "${W}"' EXIT
WR="$(cd "${W}" && pwd -P)"

export GIT_AUTHOR_NAME=tester GIT_AUTHOR_EMAIL=tester@example.invalid
export GIT_COMMITTER_NAME=tester GIT_COMMITTER_EMAIL=tester@example.invalid

# 見本を写して commit を 1 つ作る
cp -R "${ROOT}/Daihon/examples/v2" "${W}/app" || { echo "NG: 見本を写せない"; exit 1; }
(
  cd "${W}/app" &&
  git init -q &&
  git add -A &&
  git commit -q -m init
) || { echo "NG: 写しで git の commit を作れない"; exit 1; }

# 一覧をふくらませて commit する
list="${W}/app/daihon/scenarios.md"
if ! grep -q '^### セッション' "${list}"; then
  echo "NG: 写しの一覧に ### セッション の行が無い"
  exit 1
fi
awk '
  { print }
  !done && $0 ~ /^### セッション/ {
    for (i = 1; i <= 2000; i++) printf("- `pad-%04d` [P3] @solo-dev: ふくらませるための行 %04d\n", i, i)
    done = 1
  }
' "${list}" > "${W}/list.tmp" && mv "${W}/list.tmp" "${list}"
grep -q '`pad-2000`' "${list}" || { echo "NG: 一覧をふくらませられない"; exit 1; }
( cd "${W}/app" && git add -A && git commit -q -m pad ) || { echo "NG: ふくらませた一覧を commit できない"; exit 1; }

# 偽のエージェント
mkdir -p "${W}/fakebin" "${W}/calls"
cat > "${W}/fakebin/fake-agent" <<'EOF'
#!/bin/sh
W="$(cd "$(dirname "$0")/.." && pwd)"
n=$(cat "${W}/n" 2>/dev/null || echo 0)
n=$((n + 1))
echo "${n}" > "${W}/n"
d="${W}/calls/${n}"
mkdir -p "${d}/args"
basename "$0" > "${d}/name"
i=0
for a in "$@"; do
  i=$((i + 1))
  printf '%s' "${a}" > "${d}/args/${i}"
  printf '%s %s\n' "${i}" "$(wc -c < "${d}/args/${i}" | tr -d ' ')" >> "${d}/sizes"
done
: >> "${d}/sizes"
printf '%s' "${SAKKA_PROMPT_FILE-}" > "${d}/pf"
if [ -n "${SAKKA_PROMPT_FILE-}" ] && [ -f "${SAKKA_PROMPT_FILE}" ]; then
  cp "${SAKKA_PROMPT_FILE}" "${d}/prompt"
fi
exit 0
EOF
for a in claude codex agy; do
  cp "${W}/fakebin/fake-agent" "${W}/fakebin/${a}"
  chmod +x "${W}/fakebin/${a}"
done
rm -f "${W}/fakebin/fake-agent"

printf '## やってほしいこと\n\nセッションの一覧を見やすくしてほしい。\n' > "${W}/brief.md"

export SAKKA_AGENT_CMD=
export SAKKA_AGENT_ONESHOT_CMD=
export SAKKA_AGENT=
export PATH="${W}/fakebin:${ROOT}/.tools/bin:${PATH}"

count_calls() { cat "${W}/n" 2>/dev/null || echo 0; }
label_calls() {
  # $1: 前の数、$2: ラベル
  local from="$1" to k
  to="$(count_calls)"
  k=$((from + 1))
  while [ "${k}" -le "${to}" ]; do
    echo "$2" > "${W}/calls/${k}/label"
    k=$((k + 1))
  done
}

cd "${W}/app" || exit 1
for a in claude codex agy; do
  b="$(count_calls)"
  sakka write --agent "${a}" --no-commit --root . < /dev/null > "${W}/out-write-${a}.txt" 2>&1
  label_calls "${b}" write
  b="$(count_calls)"
  sakka add "セッションに色を付ける" --agent "${a}" --yes --no-commit --root . < /dev/null > "${W}/out-add-${a}.txt" 2>&1
  label_calls "${b}" add
  b="$(count_calls)"
  sakka brief "${W}/brief.md" --agent "${a}" --json --no-commit --root . < /dev/null > "${W}/out-brief-${a}.txt" 2>&1
  label_calls "${b}" brief
done
cd "${ROOT}" || exit 1

fail=0
ng() { echo "NG: $*"; fail=1; }

total="$(count_calls)"
if [ "${total}" -ne 9 ]; then
  ng "偽のエージェントの起動が 9 回でなく ${total} 回"
fi

P1="${W}/app/.daihon/sakka/prompts/"
P2="${WR}/app/.daihon/sakka/prompts/"

under_prompts() {
  # 値が写しの .daihon/sakka/prompts/ の下を指すか
  case "$1" in
    "${P1}"?*|"${P2}"?*|.daihon/sakka/prompts/?*|./.daihon/sakka/prompts/?*) return 0 ;;
  esac
  return 1
}

k=1
while [ "${k}" -le "${total}" ]; do
  d="${W}/calls/${k}"
  label="$(cat "${d}/label" 2>/dev/null || echo '?')"
  name="$(cat "${d}/name" 2>/dev/null || echo '?')"
  tag="${k} 回め（${name} ${label}）"

  # 引数 1 つのバイト数
  while read -r idx sz; do
    [ -z "${idx}" ] && continue
    if [ "${sz}" -gt 16384 ]; then
      ng "${tag} の引数 ${idx} が ${sz} バイトで 16384 を超える"
    fi
  done < "${d}/sizes"

  has_loc=0
  for f in "${d}"/args/*; do
    [ -f "${f}" ] || continue
    if grep -qF -- 'pad-' "${f}"; then ng "${tag} の引数に pad- がある"; fi
    if grep -qF -- '第 2 部 v2（台本形式）' "${f}"; then ng "${tag} の引数に 第 2 部 v2（台本形式） がある"; fi
    if grep -qF -- 'daihon check' "${f}"; then ng "${tag} の引数に daihon check がある"; fi
    if grep -qF -- 'daihon approve' "${f}"; then ng "${tag} の引数に daihon approve がある"; fi
    c="$(cat "${f}")"
    case "${c}" in
      *"${P1}"[!\ ]*|*"${P2}"[!\ ]*|*.daihon/sakka/prompts/[!\ ]*) has_loc=1 ;;
    esac
  done
  if [ "${has_loc}" -ne 1 ]; then
    ng "${tag} の引数のどれにも 写しの .daihon/sakka/prompts/ の下の場所が無い"
  fi

  pf="$(cat "${d}/pf" 2>/dev/null)"
  if ! under_prompts "${pf}"; then
    ng "${tag} の SAKKA_PROMPT_FILE が 写しの .daihon/sakka/prompts/ の下を指さない（値: ${pf}）"
  fi

  if [ "${label}" = write ] || [ "${label}" = brief ]; then
    if [ ! -f "${d}/prompt" ]; then
      ng "${tag} で指示のファイルを写せない"
    else
      psz="$(wc -c < "${d}/prompt" | tr -d ' ')"
      if [ "${psz}" -le 131072 ]; then
        ng "${tag} の指示のファイルが ${psz} バイトで 131072 バイトより大きくない"
      fi
      if ! grep -qF -- 'pad-2000' "${d}/prompt"; then
        ng "${tag} の指示のファイルに pad-2000 が無い"
      fi
    fi
  fi
  k=$((k + 1))
done

left="$(find "${W}/app/.daihon/sakka/prompts" -mindepth 1 2>/dev/null)"
if [ -n "${left}" ]; then
  ng "9 回のあと .daihon/sakka/prompts の下に残りがある: $(echo "${left}" | head -n 1)"
fi

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
exit 0
