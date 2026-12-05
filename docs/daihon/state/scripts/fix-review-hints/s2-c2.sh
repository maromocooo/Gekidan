#!/usr/bin/env bash
# daihon-check: fix-review-hints/s2-c2
# def-hash: sha256:c42ff6fa1a863cfd5795b59446ba326b45d82018f41a251e06af44add5f32851
# 小さなリポジトリ（README.md と tests/tool_test.sh）を作り、見本の台本 v2 の写しに
# サブモジュール tool として入れて git に入れる。にせの開発役でサブモジュールの中の
# 2 つのファイルの行を書き換え（commit はしない）、session-handoff の修正ループを
# モデルなしで回し、締めに tool/README.md と tool/tests/tool_test.sh が行数つきで出ることを確かめる。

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

S="${d}/try-fixhints-sub"
w="${d}/try-fixhints5"
tools="${d}/try-fixhints-tools"
out="${d}/out.txt"
mkdir -p "${tools}" "${S}/tests" || exit 1

# サブモジュールにするリポジトリと、それを入れた写しを作る
(
  cd "${S}" &&
    printf '%s\n' '# tool' >README.md &&
    printf '%s\n' 'test 1 = 1' >tests/tool_test.sh &&
    git init -q &&
    git add -A &&
    git -c user.name=t -c user.email=t@example.invalid commit -qm sub &&
    cp -R "${ROOT}/Daihon/examples/v2" "${w}" &&
    cd "${w}" &&
    git init -q &&
    git -c protocol.file.allow=always submodule add -q "${S}" tool &&
    git add -A &&
    git -c user.name=t -c user.email=t@example.invalid commit -qm base
) || { echo "NG: 写しの準備に失敗" >&2; exit 1; }

# にせの開発役（サブモジュールの中の 2 つのファイルの行を書き換える。commit しない）
cat >"${tools}/worker-sub.sh" <<'EOF'
printf '%s\n' '# tool (changed)' > tool/README.md
printf '%s\n' 'test 2 = 2' > tool/tests/tool_test.sh
EOF

code=0
(
  cd "${w}" &&
    SAMPLE_CLI_FULL=1 PATH="${ROOT}/Daihon/examples/sample-project:${PATH}" \
      "${KANTOKU}" fix --scenario session-handoff --yes --no-model --max-retries 1 \
      --worker "cmd:sh ${tools}/worker-sub.sh" >"${out}" 2>"${d}/err.txt"
) || code=$?

fail=0
if [ "${code}" -ne 0 ]; then
  echo "NG: kantoku fix の終了コードが ${code}" >&2
  fail=1
else
  echo "OK: kantoku fix の終了コードが 0"
fi

grep -v '^[[:space:]]*$' "${out}" >"${d}/nonempty.txt" || true
n="$(wc -l <"${d}/nonempty.txt" | tr -d ' ')"
if [ "${n}" -lt 1 ]; then
  echo "NG: 標準出力に空でない行が無い" >&2
  cat "${d}/err.txt" >&2
  exit 1
fi

last="$(sed -n "${n}p" "${d}/nonempty.txt")"
case "${last}" in
  "判定: merge してよい"*) echo "OK: 最後の空でない行が判定: merge してよい で始まる" ;;
  *) echo "NG: 最後の空でない行が判定: merge してよい で始まらない: ${last}" >&2; fail=1 ;;
esac

# それより前（最後の空でない行を除いた空でない行）に、ファイルごとの行が 1 行ずつある
head -n "$((n - 1))" "${d}/nonempty.txt" >"${d}/before.txt"

check_line() {
  # $1: ファイルの場所, $2: 足した行数の表記, $3: 消した行数の表記
  c="$(grep -F -- "$1" "${d}/before.txt" | grep -F -- "$2" | grep -F -c -- "$3" || true)"
  if [ "${c}" -eq 1 ]; then
    echo "OK: $1 と $2 と $3 を含む行が 1 行ある"
  else
    echo "NG: $1 と $2 と $3 を含む行が ${c} 行" >&2
    fail=1
  fi
}

check_line 'tool/README.md' '+1' '-1'
check_line 'tool/tests/tool_test.sh' '+1' '-1'

if [ "${fail}" -ne 0 ]; then
  echo "--- 標準出力 ---" >&2
  cat "${out}" >&2
fi
exit "${fail}"
