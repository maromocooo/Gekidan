#!/usr/bin/env bash
# daihon-check: sakka-in-agent/s2-c2
# def-hash: sha256:8a9e9f23b79042fb3213151c64b0d46c16731159269a34168f2b94782545c8a6
# 既定の起動コマンド: sakka brief は書く 1 回きりの形（-p・acceptEdits、plan や確認飛ばしや人の記録の許しは無し）、sakka add は今までどおり plan

ROOT="$(pwd)"
if [ ! -x "${ROOT}/.tools/bin/sakka" ]; then
  echo "NG: .tools/bin/sakka が無い"
  exit 1
fi

W="$(mktemp -d)"
trap 'rm -rf "${W}"' EXIT

cp -R "${ROOT}/Daihon/examples/v2" "${W}/app" || { echo "NG: 見本を写せない"; exit 1; }
cd "${W}/app" || { echo "NG: 写しに入れない"; exit 1; }
git init -q && git add -A && git -c user.name=sakka-test -c user.email=sakka-test@example.invalid commit -qm base \
  || { echo "NG: 写しの git の準備に失敗"; exit 1; }

cat > "${W}/brief.md" <<'EOF'
## やってほしいこと
目印の依頼: rename-7d3
EOF

# 偽の claude: 受け取った引数を 1 つずつ（引数の中の改行は空白にして）1 行ずつ args-<回>.txt に書き、0 で終わる
mkdir -p "${W}/fakebin"
cat > "${W}/fakebin/claude" <<EOF
#!/bin/sh
n=1
while [ -e "${W}/args-\${n}.txt" ]; do n=\$((n + 1)); done
: > "${W}/args-\${n}.txt"
for a in "\$@"; do
  printf '%s' "\${a}" | tr '\n\r' '  ' >> "${W}/args-\${n}.txt"
  printf '\n' >> "${W}/args-\${n}.txt"
done
exit 0
EOF
chmod +x "${W}/fakebin/claude"

export SAKKA_AGENT_CMD=
export SAKKA_AGENT_ONESHOT_CMD=
export SAKKA_AGENT=

PATH="${W}/fakebin:${ROOT}/.tools/bin:${PATH}" sakka brief "${W}/brief.md" --agent claude --json --no-commit --root . > "${W}/brief-out.txt" 2> "${W}/brief-err.txt"
echo "brief exit=$?"
PATH="${W}/fakebin:${ROOT}/.tools/bin:${PATH}" sakka add "セッションに色を付ける" --agent claude --yes --no-commit --root . > "${W}/add-out.txt" 2> "${W}/add-err.txt"
echo "add exit=$?"

fail=0
ng() { echo "NG: $1"; fail=1; }

count=0
for f in "${W}"/args-*.txt; do
  [ -e "${f}" ] && count=$((count + 1))
done
if [ "${count}" -ne 2 ]; then
  ng "偽の claude の起動が 2 回でない（${count} 回）: brief: $(head -c 200 "${W}/brief-err.txt" | tr '\n' ' ') / add: $(head -c 200 "${W}/add-err.txt" | tr '\n' ' ')"
  exit 1
fi

# 2000 文字を超える引数（プロンプトの本文）を除く
LC_ALL=en_US.UTF-8 awk 'length($0) <= 2000' "${W}/args-1.txt" > "${W}/brief-args.txt"
LC_ALL=en_US.UTF-8 awk 'length($0) <= 2000' "${W}/args-2.txt" > "${W}/add-args.txt"

echo "--- sakka brief の引数（長いものを除く）"
cat "${W}/brief-args.txt"
echo "--- sakka add の引数（長いものを除く）"
cat "${W}/add-args.txt"

grep -qx -- '-p' "${W}/brief-args.txt" || ng "sakka brief の引数に -p が無い"
grep -qx -- 'acceptEdits' "${W}/brief-args.txt" || ng "sakka brief の引数に acceptEdits が無い"
for bad in 'plan' 'bypassPermissions' 'dangerously' 'daihon check' 'daihon approve'; do
  if grep -qF -- "${bad}" "${W}/brief-args.txt"; then
    ng "sakka brief の引数に「${bad}」を含むものがある: $(grep -F -- "${bad}" "${W}/brief-args.txt" | head -n 1)"
  fi
done
grep -qF -- 'plan' "${W}/add-args.txt" || ng "sakka add の引数に plan が無い"

exit "${fail}"
