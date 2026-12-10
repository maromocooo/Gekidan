#!/usr/bin/env bash
# daihon-check: sakka-prompt-in-file/s2-c3
# def-hash: sha256:aa203fd293df147fdb5ef44174c98e56e75ff3047d4485dffe8015a4a7731345
# 差し込みの無い自分で決めたテンプレート（write と brief）では、台本が大きくても止まらず、
# 代役は短い文 1 つを最後の引数で受け取り、全文は SAKKA_PROMPT_FILE のファイルで受け取ることを確かめる。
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

# s1-c1 と同じふくらませた写し
cp -R "${ROOT}/Daihon/examples/v2" "${W}/app" || { echo "NG: 見本を写せない"; exit 1; }
(
  cd "${W}/app" &&
  git init -q &&
  git add -A &&
  git commit -q -m init
) || { echo "NG: 写しで git の commit を作れない"; exit 1; }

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

printf '## やってほしいこと\n\nセッションの一覧を見やすくしてほしい。\n' > "${W}/brief.md"

# 代役: 回ごとに、引数の数・最後の引数・SAKKA_PROMPT_FILE の値と中身を残す
cat > "${W}/agent.sh" <<EOF
#!/bin/sh
n=\$(cat "${W}/n" 2>/dev/null || echo 0)
n=\$((n + 1))
echo "\${n}" > "${W}/n"
printf '%s\n' "\$#" > "${W}/argc-\${n}.txt"
last=""
for a in "\$@"; do last="\${a}"; done
printf '%s' "\${last}" > "${W}/last-\${n}.txt"
printf '%s' "\${SAKKA_PROMPT_FILE-}" > "${W}/path-\${n}.txt"
if [ -n "\${SAKKA_PROMPT_FILE-}" ] && [ -f "\${SAKKA_PROMPT_FILE}" ]; then
  cat "\${SAKKA_PROMPT_FILE}" > "${W}/prompt-\${n}.txt"
fi
exit 0
EOF

export PATH="${ROOT}/.tools/bin:${PATH}"

cd "${W}/app" || exit 1
SAKKA_AGENT_CMD="sh ${W}/agent.sh" sakka write --no-commit --root . < /dev/null > "${W}/out-write.txt" 2>&1
SAKKA_AGENT_ONESHOT_CMD="sh ${W}/agent.sh" sakka brief "${W}/brief.md" --json --no-commit --root . < /dev/null > "${W}/out-brief.txt" 2>&1
cd "${ROOT}" || exit 1

fail=0
ng() { echo "NG: $*"; fail=1; }

total="$(cat "${W}/n" 2>/dev/null || echo 0)"
if [ "${total}" -ne 2 ]; then
  ng "代役の起動が 2 回でなく ${total} 回（write の出力: $(head -n 1 "${W}/out-write.txt" | cut -c1-160)／brief の出力: $(head -n 1 "${W}/out-brief.txt" | cut -c1-160)）"
fi

P1="${W}/app/.daihon/sakka/prompts/"
P2="${WR}/app/.daihon/sakka/prompts/"

under_prompts() {
  case "$1" in
    "${P1}"?*|"${P2}"?*|.daihon/sakka/prompts/?*|./.daihon/sakka/prompts/?*) return 0 ;;
  esac
  return 1
}

k=1
while [ "${k}" -le "${total}" ]; do
  tag="${k} 回め"
  argc="$(tr -d '[:space:]' < "${W}/argc-${k}.txt" 2>/dev/null)"
  if [ "${argc}" != 1 ]; then
    ng "${tag} の受け取った引数の数が 1 でない（${argc}）"
  fi

  last="${W}/last-${k}.txt"
  sz="$(wc -c < "${last}" 2>/dev/null | tr -d '[:space:]')"
  sz="${sz:-0}"
  if [ "${sz}" -eq 0 ]; then
    ng "${tag} の最後の引数が空"
  fi
  if [ "${sz}" -gt 16384 ]; then
    ng "${tag} の最後の引数が ${sz} バイトで 16384 を超える"
  fi
  c="$(cat "${last}" 2>/dev/null)"
  case "${c}" in
    *"${P1}"[!\ ]*|*"${P2}"[!\ ]*|*.daihon/sakka/prompts/[!\ ]*) : ;;
    *) ng "${tag} の最後の引数に 写しの .daihon/sakka/prompts/ の下の場所が無い" ;;
  esac
  if grep -qF -- 'daihon check' "${last}" 2>/dev/null; then ng "${tag} の最後の引数に daihon check がある"; fi
  if grep -qF -- 'daihon approve' "${last}" 2>/dev/null; then ng "${tag} の最後の引数に daihon approve がある"; fi

  pf="$(cat "${W}/path-${k}.txt" 2>/dev/null)"
  if ! under_prompts "${pf}"; then
    ng "${tag} の SAKKA_PROMPT_FILE が 写しの .daihon/sakka/prompts/ の下を指さない（値: ${pf}）"
  fi

  pr="${W}/prompt-${k}.txt"
  if [ ! -f "${pr}" ]; then
    ng "${tag} で指示のファイルを写せない"
  else
    psz="$(wc -c < "${pr}" | tr -d '[:space:]')"
    if [ "${psz}" -le 131072 ]; then
      ng "${tag} の指示のファイルが ${psz} バイトで 131072 バイトより大きくない"
    fi
    if ! grep -qF -- 'pad-2000' "${pr}"; then
      ng "${tag} の指示のファイルに pad-2000 が無い"
    fi
  fi
  k=$((k + 1))
done

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
exit 0
