#!/usr/bin/env bash
# daihon-check: fix-review-hints/s2-c1
# def-hash: sha256:fcd722c1a7620ab33f1d1414654a74e1aa68dda1c06f1b6ccb81f44f993dbe6e
# 見本の台本 v2 を一時フォルダに写し、前からあるファイル（README.md・docs/usage.md・
# tests/test_cli.sh・src/app.sh）を足して git に入れる。にせの開発役で既存のファイルを
# 書き換え・新しいファイルを足してから、session-handoff の修正ループをモデルなしで回し、
# 締めに既存の文書とテストの変更が行数つきで出て、新しいファイルとソースは出ないことを確かめる。

ROOT="$(pwd)"

KANTOKU=""
if command -v kantoku >/dev/null 2>&1; then
  KANTOKU="$(command -v kantoku)"
elif [ -x "${HOME}/Gekidan/.tools/bin/kantoku" ]; then
  KANTOKU="${HOME}/Gekidan/.tools/bin/kantoku"
elif [ -x "${ROOT}/Kantoku/target/release/kantoku" ]; then
  KANTOKU="${ROOT}/Kantoku/target/release/kantoku"
else
  echo "kantoku の実行ファイルが見つからない" >&2
  exit 77
fi
if [ ! -d "${ROOT}/Daihon/examples/v2" ] || [ ! -d "${ROOT}/Daihon/examples/sample-project" ]; then
  echo "見本（Daihon/examples/v2 か sample-project）が見つからない" >&2
  exit 77
fi
command -v git >/dev/null 2>&1 || { echo "git が無い" >&2; exit 77; }

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

w="${d}/try-fixhints4"
tools="${d}/try-fixhints-tools"
out="${d}/out.txt"
mkdir -p "${tools}" || exit 1
cp -R "${ROOT}/Daihon/examples/v2" "${w}" || exit 1

# 写しに前からあるファイルを作ってから git に入れる
(
  cd "${w}" &&
    mkdir -p docs tests src &&
    printf '%s\n' '# demo' '引き継ぎ先は 1 つだけ指定できる' >README.md &&
    printf '%s\n' 'usage: demo' >docs/usage.md &&
    printf '%s\n' 'test "$(sh src/app.sh)" = one' >tests/test_cli.sh &&
    printf '%s\n' 'echo one' >src/app.sh &&
    git init -q &&
    git add -A &&
    git -c user.name=t -c user.email=t@example.invalid commit -qm base
) || { echo "NG: 写しの準備に失敗" >&2; exit 1; }

# にせの開発役
cat >"${tools}/worker.sh" <<'EOF'
printf '%s\n' '# demo' '引き継ぎ先はいくつでも指定できる' > README.md
printf '%s\n' 'option: --to' 'option: --all' >> docs/usage.md
printf '%s\n' 'test "$(sh src/app.sh)" = two' > tests/test_cli.sh
printf '%s\n' 'echo two' > src/app.sh
mkdir -p tests
printf '%s\n' 'test 1 = 1' > tests/test_new.sh
touch fixed.txt
EOF

code=0
(
  cd "${w}" &&
    SAMPLE_CLI_FULL=1 PATH="${ROOT}/Daihon/examples/sample-project:${PATH}" \
      "${KANTOKU}" fix --scenario session-handoff --yes --no-model --max-retries 1 \
      --worker "cmd:sh ${tools}/worker.sh" >"${out}" 2>"${d}/err.txt"
) || code=$?

fail=0
if [ "${code}" -ne 0 ]; then
  echo "NG: kantoku fix の終了コードが ${code}" >&2
  fail=1
fi

grep -v '^[[:space:]]*$' "${out}" >"${d}/nonempty.txt" || true
n="$(wc -l <"${d}/nonempty.txt" | tr -d ' ')"
if [ "${n}" -lt 2 ]; then
  echo "NG: 標準出力の空でない行が ${n} 行しかない" >&2
  cat "${out}" >&2
  exit 1
fi

last="$(sed -n "${n}p" "${d}/nonempty.txt")"
prev="$(sed -n "$((n - 1))p" "${d}/nonempty.txt")"

case "${last}" in
  "判定: merge してよい"*) echo "OK: 最後の空でない行が判定: merge してよい で始まる" ;;
  *) echo "NG: 最後の空でない行が判定: merge してよい で始まらない: ${last}" >&2; fail=1 ;;
esac

if printf '%s\n' "${prev}" | grep -q 'commit' && printf '%s\n' "${prev}" | grep -q 'git status'; then
  echo "OK: 直前の空でない行に commit と git status がある"
else
  echo "NG: 直前の空でない行に commit と git status がそろっていない: ${prev}" >&2
  fail=1
fi

# それより前（最後の 2 行を除いた空でない行）に、ファイルごとの行が 1 行ずつある
head -n "$((n - 2))" "${d}/nonempty.txt" >"${d}/before.txt"

count_line() {
  # $1: ファイル名, $2: 足した行数の表記, $3: 消した行数の表記
  grep -F -- "$1" "${d}/before.txt" | grep -F -- "$2" | grep -F -c -- "$3" || true
}

check_line() {
  c="$(count_line "$1" "$2" "$3")"
  if [ "${c}" -eq 1 ]; then
    echo "OK: $1 と $2 と $3 を含む行が 1 行ある"
  else
    echo "NG: $1 と $2 と $3 を含む行が ${c} 行" >&2
    fail=1
  fi
}

check_line 'README.md' '+1' '-1'
check_line 'docs/usage.md' '+2' '-0'
check_line 'tests/test_cli.sh' '+1' '-1'

# 標準出力のどの行にも、新しいファイルとソースが無い
for f in 'tests/test_new.sh' 'src/app.sh' 'fixed.txt'; do
  if grep -q -F -- "${f}" "${out}"; then
    echo "NG: 標準出力に ${f} がある:" >&2
    grep -n -F -- "${f}" "${out}" >&2
    fail=1
  else
    echo "OK: 標準出力に ${f} が無い"
  fi
done

if [ "${fail}" -ne 0 ]; then
  echo "--- 標準出力 ---" >&2
  cat "${out}" >&2
fi
exit "${fail}"
