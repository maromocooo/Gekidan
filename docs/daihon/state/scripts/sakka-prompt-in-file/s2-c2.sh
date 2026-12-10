#!/usr/bin/env bash
# daihon-check: sakka-prompt-in-file/s2-c2
# def-hash: sha256:b3a647a34d98d2017e9d433080222567328572981f3250cef512264133c1b45a
# {prompt} を使う自分で決めたテンプレートで、ふくらませない見本なら、
# sakka add が今までどおり全文を 1 つの引数に差し込んで代役を起こすことを確かめる。
set -u

ROOT="$(pwd)"
SAKKA_BIN="${ROOT}/.tools/bin/sakka"
if [ ! -x "${SAKKA_BIN}" ]; then
  echo "sakka の実行ファイルが無い（.tools/bin/sakka）" >&2
  exit 77
fi
for t in git cmp; do
  if ! command -v "${t}" >/dev/null 2>&1; then
    echo "${t} が無い" >&2
    exit 77
  fi
done

W="$(mktemp -d)"
trap 'rm -rf "${W}"' EXIT

export GIT_AUTHOR_NAME=tester GIT_AUTHOR_EMAIL=tester@example.invalid
export GIT_COMMITTER_NAME=tester GIT_COMMITTER_EMAIL=tester@example.invalid

# ふくらませない見本の写しを作り、commit を 1 つ作る
cp -R "${ROOT}/Daihon/examples/v2" "${W}/app" || { echo "NG: 見本を写せない"; exit 1; }
(
  cd "${W}/app" &&
  git init -q &&
  git add -A &&
  git commit -q -m init
) || { echo "NG: 写しで git の commit を作れない"; exit 1; }

# 代役: 引数の数と最後の引数を書き、SAKKA_PROMPT_FILE の中身を写す
cat > "${W}/agent.sh" <<EOF
#!/bin/sh
printf '%s\n' "\$#" > "${W}/argc.txt"
last=""
for a in "\$@"; do last="\$a"; done
printf '%s' "\$last" > "${W}/last.txt"
if [ -n "\${SAKKA_PROMPT_FILE:-}" ] && [ -f "\${SAKKA_PROMPT_FILE}" ]; then
  cat "\${SAKKA_PROMPT_FILE}" > "${W}/prompt.txt"
fi
exit 0
EOF

export PATH="${ROOT}/.tools/bin:${PATH}"

cd "${W}/app" || exit 1
SAKKA_AGENT_ONESHOT_CMD="sh ${W}/agent.sh {prompt}" sakka add "セッションに色を付ける" --yes --no-commit --root . > "${W}/out.txt" 2>&1 < /dev/null
code=$?
cd "${ROOT}" || exit 1

if [ ! -f "${W}/argc.txt" ]; then
  echo "NG: 代役が起動していない（終了コード ${code}、出力: $(head -n 1 "${W}/out.txt" | cut -c1-200)）"
  exit 1
fi

fail=0
ng() { echo "NG: $*"; fail=1; }

argc="$(tr -d '[:space:]' < "${W}/argc.txt")"
if [ "${argc}" != 1 ]; then
  ng "受け取った引数の数が 1 でない（${argc}）"
fi

size="$(wc -c < "${W}/last.txt" | tr -d '[:space:]')"
if [ "${size}" -lt 200 ]; then
  ng "最後の引数が 200 バイト未満（${size} バイト）"
fi

if [ ! -f "${W}/prompt.txt" ]; then
  ng "SAKKA_PROMPT_FILE の中身を写せなかった（値が無いか、ファイルが無い）"
elif ! cmp -s "${W}/last.txt" "${W}/prompt.txt"; then
  psize="$(wc -c < "${W}/prompt.txt" | tr -d '[:space:]')"
  ng "最後の引数（${size} バイト）が写した指示のファイル（${psize} バイト）の中身と同じでない"
fi

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
exit 0
