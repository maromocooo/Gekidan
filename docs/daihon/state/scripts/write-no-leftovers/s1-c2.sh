#!/usr/bin/env bash
# daihon-check: write-no-leftovers/s1-c2
# def-hash: sha256:c45b12ca3e37c6ee058dd756a08a76742f53eaf2c53529d77c992ffa3eca122a
# s1-c1 の準備（空のリポジトリで sakka install と最初の sakka write）を一時フォルダでやり直してから、
# スキルのフォルダを .gitignore に足して commit し、一覧に 1 行足すだけの偽の Sakka で sakka write を打つ。
# sakka write が 0 で終わり、最後の commit の件名が sakka: で始まって session-rename を含み、
# out2.txt に .claude/skills/sakka を含む行が無いかを確かめる。
set -u

ROOT="$(pwd)"
for t in sakka daihon; do
  if [ ! -x "${ROOT}/.tools/bin/${t}" ]; then
    echo "SKIP: .tools/bin/${t} が無い"
    exit 77
  fi
done
if [ ! -d "${ROOT}/Daihon/examples/v2/daihon" ]; then
  echo "SKIP: Daihon/examples/v2/daihon が無い"
  exit 77
fi
for c in git perl; do
  command -v "${c}" > /dev/null 2>&1 || { echo "SKIP: ${c} が無い"; exit 77; }
done

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT
W="${d}/try-leftover"
mkdir -p "${W}/app"
printf '[user]\n\tname = sakka-test\n\temail = sakka-test@example.invalid\n' > "${W}/gitconfig"
printf 'daihon init --v2 --project app > /dev/null && cp -R "%s/Daihon/examples/v2/daihon/." daihon/ && rm -rf daihon/state\n' "${ROOT}" > "${W}/agent.sh"

cd "${W}/app" || exit 1
GIT_CONFIG_GLOBAL="${W}/gitconfig" git init -q || { echo "FAIL: git init"; exit 1; }

# s1-c1 の準備
PATH="${ROOT}/.tools/bin:${PATH}" sakka install --target claude --root . > "${W}/install.txt" 2>&1 \
  || { echo "FAIL: 準備の sakka install が落ちた"; cat "${W}/install.txt"; exit 1; }
PATH="${ROOT}/.tools/bin:${PATH}" GIT_CONFIG_GLOBAL="${W}/gitconfig" SAKKA_AGENT_CMD="sh ${W}/agent.sh" sakka write --root . > "${W}/out1.txt" 2>&1 \
  || { echo "FAIL: 準備の 1 回目の sakka write が落ちた"; cat "${W}/out1.txt"; exit 1; }

# s1-c2 の操作
printf '.claude/\n' >> .gitignore && git add .gitignore && GIT_CONFIG_GLOBAL="${W}/gitconfig" git commit -qm ignore-skill \
  || { echo "FAIL: .gitignore の commit が落ちた"; exit 1; }
perl -pe 's/^## 見送り/- \x60session-rename\x60 [P3] \@solo-dev: セッションの名前を後から変える\n\n## 見送り/' daihon/scenarios.md > "${W}/new.md" \
  || { echo "FAIL: new.md を作れなかった"; exit 1; }

PATH="${ROOT}/.tools/bin:${PATH}" GIT_CONFIG_GLOBAL="${W}/gitconfig" SAKKA_AGENT_CMD="sh -c 'cp ${W}/new.md daihon/scenarios.md'" sakka write --root . > "${W}/out2.txt" 2>&1
code=$?

fail=0
if [ "${code}" -ne 0 ]; then
  echo "FAIL: sakka write の終了コードが ${code}"
  fail=1
fi

subject="$(GIT_CONFIG_GLOBAL="${W}/gitconfig" git log -1 --format=%s 2>&1)"
case "${subject}" in
  sakka:*) ;;
  *) echo "FAIL: git log -1 --format=%s が sakka: で始まらない: ${subject}"; fail=1 ;;
esac
case "${subject}" in
  *session-rename*) ;;
  *) echo "FAIL: git log -1 --format=%s に session-rename が無い: ${subject}"; fail=1 ;;
esac

if grep -qF '.claude/skills/sakka' "${W}/out2.txt"; then
  echo "FAIL: out2.txt に .claude/skills/sakka を含む行がある"
  fail=1
fi

if [ "${fail}" -ne 0 ]; then
  echo "--- subject"; printf '%s\n' "${subject}"
  echo "--- out2.txt"; cat "${W}/out2.txt"
  exit 1
fi
echo "OK: ${subject}"
exit 0
