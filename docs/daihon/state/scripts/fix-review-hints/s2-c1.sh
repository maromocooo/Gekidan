#!/usr/bin/env bash
# daihon-check: fix-review-hints/s2-c1
# def-hash: sha256:f961a862cc76e8baa3108d4be8ee0c2843ced4f7c997959bf6e36cb8bc064fde
# 見本の台本 v2 を一時フォルダに写し、前からあるファイル（README.md・docs/usage.md・
# tests/test_cli.sh・src/app.sh）を足し、commit の前に準備 H（session-handoff/s1-c1 の
# チェックの行・状態の記録・再実行用スクリプトを写しから除く）をしてから git に入れる。
# にせの開発役で既存のファイルを書き換え・新しいファイルを足してから、session-handoff の
# 修正ループをモデルなしで回し、締めに既存の文書とテストの変更が行数つきで出て、
# 新しいファイルとソースは出ないことを確かめる。

ROOT="$(pwd)"

KANTOKU=""
if command -v kantoku >/dev/null 2>&1; then
  KANTOKU="$(command -v kantoku)"
elif [ -x "${HOME}/Gekidan/.tools/bin/kantoku" ]; then
  KANTOKU="${HOME}/Gekidan/.tools/bin/kantoku"
elif [ -x "${ROOT}/Kantoku/target/release/kantoku" ]; then
  KANTOKU="${ROOT}/Kantoku/target/release/kantoku"
else
  echo "kantoku の実行ファイルが見つからない"
  exit 77
fi
if [ ! -d "${ROOT}/Daihon/examples/v2" ] || [ ! -d "${ROOT}/Daihon/examples/sample-project" ]; then
  echo "見本（Daihon/examples/v2 か sample-project）が見つからない"
  exit 77
fi
command -v git >/dev/null 2>&1 || { echo "git が無い"; exit 77; }
command -v jq >/dev/null 2>&1 || { echo "jq が無い"; exit 77; }

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

w="${d}/try-fixhints4"
tools="${d}/try-fixhints-tools"
out="${d}/out.txt"
H="${d}/h"
mkdir -p "${tools}" "${H}" || exit 1
cp -R "${ROOT}/Daihon/examples/v2" "${w}" || { echo "NG: 見本の写しに失敗"; exit 1; }

# 写しに前からあるファイルを作り、準備 H をしてから git に入れる
(
  cd "${w}" &&
    mkdir -p docs tests src &&
    printf '%s\n' '# demo' '引き継ぎ先は 1 つだけ指定できる' >README.md &&
    printf '%s\n' 'usage: demo' >docs/usage.md &&
    printf '%s\n' 'test "$(sh src/app.sh)" = one' >tests/test_cli.sh &&
    printf '%s\n' 'echo one' >src/app.sh &&
    awk '/^- \[auto\] s1-c1:/{skip=1;next} skip&&/^  - /{next} {skip=0;print}' daihon/scenarios/session-handoff.md >"${H}/sh.md" &&
    cp "${H}/sh.md" daihon/scenarios/session-handoff.md &&
    jq 'del(.checks["s1-c1"])' daihon/state/scenarios/session-handoff.json >"${H}/sh.json" &&
    cp "${H}/sh.json" daihon/state/scenarios/session-handoff.json &&
    rm -f daihon/state/scripts/session-handoff/s1-c1.sh &&
    git init -q &&
    git add -A &&
    git -c user.name=t -c user.email=t@example.invalid commit -qm base
) || { echo "NG: 写しの準備（前からあるファイル・準備 H・commit）に失敗"; exit 1; }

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
  echo "NG: kantoku fix の終了コードが ${code}"
  fail=1
fi

grep -v '^[[:space:]]*$' "${out}" >"${d}/nonempty.txt" || true
n="$(wc -l <"${d}/nonempty.txt" | tr -d ' ')"
if [ "${n}" -lt 2 ]; then
  echo "NG: 標準出力の空でない行が ${n} 行しかない"
  cat "${out}" >&2
  cat "${d}/err.txt" >&2
  exit 1
fi

last="$(sed -n "${n}p" "${d}/nonempty.txt")"
prev="$(sed -n "$((n - 1))p" "${d}/nonempty.txt")"

case "${last}" in
  "判定: merge してよい"*) echo "OK: 最後の空でない行が 判定: merge してよい で始まる" ;;
  *) echo "NG: 最後の空でない行が 判定: merge してよい で始まらない: ${last}"; fail=1 ;;
esac

if printf '%s\n' "${prev}" | grep -qF 'commit' && printf '%s\n' "${prev}" | grep -qF 'git status'; then
  echo "OK: 直前の空でない行に commit と git status がある"
else
  echo "NG: 直前の空でない行に commit と git status がそろっていない: ${prev}"
  fail=1
fi

# それより前（最後の 2 行を除いた空でない行）に、ファイルごとの行が 1 行ずつある
head -n "$((n - 2))" "${d}/nonempty.txt" >"${d}/before.txt"

check_line() {
  # $1: ファイル名, $2: 足した行数の表記, $3: 消した行数の表記
  c="$(grep -F -- "$1" "${d}/before.txt" | grep -F -- "$2" | grep -F -c -- "$3" || true)"
  if [ "${c}" -eq 1 ]; then
    echo "OK: $1 と $2 と $3 を含む行が 1 行ある"
  else
    echo "NG: 判定より前に $1 と $2 と $3 を含む行が ${c} 行ある（1 行のはず）"
    fail=1
  fi
}

check_line 'README.md' '+1' '-1'
check_line 'docs/usage.md' '+2' '-0'
check_line 'tests/test_cli.sh' '+1' '-1'

# 標準出力のどの行にも、新しいファイルとソースが無い
for f in 'tests/test_new.sh' 'src/app.sh' 'fixed.txt'; do
  if grep -q -F -- "${f}" "${out}"; then
    echo "NG: 標準出力に ${f} がある"
    grep -n -F -- "${f}" "${out}" >&2
    fail=1
  else
    echo "OK: 標準出力に ${f} が無い"
  fi
done

if [ "${fail}" -ne 0 ]; then
  echo "--- 標準出力 ---" >&2
  cat "${out}" >&2
  echo "--- 標準エラー ---" >&2
  cat "${d}/err.txt" >&2
fi
exit "${fail}"
