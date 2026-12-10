#!/usr/bin/env bash
# daihon-check: sakka-prompt-in-file/s2-c1
# def-hash: sha256:19184bf99347bf0b7d4d9c12fc547444f87d80777a8f7f20c4971606f30d9522
# {prompt} を使う自分で決めたテンプレートで、ふくらませた台本の全文が大きすぎるとき、
# write と brief が代役を起こす前に止まり、{prompt_file} と {kickoff} の書き方を 1 行で案内することを確かめる。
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

export GIT_AUTHOR_NAME=tester GIT_AUTHOR_EMAIL=tester@example.invalid
export GIT_COMMITTER_NAME=tester GIT_COMMITTER_EMAIL=tester@example.invalid

# 見本を写して commit を 1 つ作る（s1-c1 と同じ）
cp -R "${ROOT}/Daihon/examples/v2" "${W}/app" || { echo "NG: 見本を写せない"; exit 1; }
(
  cd "${W}/app" &&
  git init -q &&
  git add -A &&
  git commit -q -m init
) || { echo "NG: 写しで git の commit を作れない"; exit 1; }

# 一覧をふくらませて commit する（s1-c1 と同じ）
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

# 代役: started.txt に 1 行書くだけ
cat > "${W}/agent.sh" <<EOF
#!/bin/sh
echo started >> "${W}/started.txt"
exit 0
EOF

export PATH="${ROOT}/.tools/bin:${PATH}"

cd "${W}/app" || exit 1
{
  SAKKA_AGENT_CMD="sh ${W}/agent.sh {prompt}" sakka write --no-commit --root . < /dev/null
  echo "exit=$?"
} > "${W}/out1.txt" 2>&1
{
  SAKKA_AGENT_ONESHOT_CMD="sh ${W}/agent.sh {prompt}" sakka brief "${W}/brief.md" --json --no-commit --root . < /dev/null
  echo "exit=$?"
} > "${W}/out2.txt" 2>&1
cd "${ROOT}" || exit 1

fail=0
ng() { echo "NG: $*"; fail=1; }

for k in 1 2; do
  if [ "${k}" = 1 ]; then tag="1 回め（write）"; else tag="2 回め（brief）"; fi
  e="$(grep '^exit=' "${W}/out${k}.txt" | tail -n 1 | sed 's/^exit=//')"
  if [ -z "${e}" ]; then
    ng "${tag} の exit= の行が無い"
  elif [ "${e}" = 0 ]; then
    ng "${tag} の終了コードが 0（止まらなかった）"
  fi
done

if [ -e "${W}/started.txt" ]; then
  ng "代役が起動した（started.txt ができた）"
fi

if ! cat "${W}/out1.txt" "${W}/out2.txt" | grep -F '{prompt_file}' | grep -qF '{kickoff}'; then
  ng "2 回の出力のどれにも {prompt_file} と {kickoff} が同じ 1 行の中にある行が無い（1 回め: $(grep -v '^exit=' "${W}/out1.txt" | head -n 1 | cut -c1-200)）"
fi

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
exit 0
