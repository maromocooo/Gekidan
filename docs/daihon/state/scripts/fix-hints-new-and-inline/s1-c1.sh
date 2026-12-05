#!/usr/bin/env bash
# daihon-check: fix-hints-new-and-inline/s1-c1
# def-hash: sha256:fae8ed2a193f9c22f3fe42d2363dbc64fa38cd45d94a6610df229cc5fdf1cce2
# 見本の台本 v2 を一時フォルダに写して git に入れ、commit のあとに
# .kantoku/merged-baseline.json（at = 2026-12-01）を書いてから、session-handoff の修正ループを
# モデルなし・決め打ちの開発役（touch fixed.txt）で回す。別の写しで --json 付きでも回す。
# どちらも終了コード 0、標準出力の最後の空でない行が「判定: merge してよい」で始まり、
# それより前に「通っていた」「session-handoff/s1-c2」「今回」を含む行と「直す前から通っている」を
# 含む行があり、JSON の {passed_before, passed_before_new} が両方 ["session-handoff/s1-c2"] か確かめる。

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
command -v jq >/dev/null 2>&1 || { echo "jq が無い" >&2; exit 77; }

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

# 写しを作って git に入れ、commit のあとで控えを書く
prepare() {
  w="$1"
  cp -R "${ROOT}/Daihon/examples/v2" "${w}" || return 1
  (
    cd "${w}" &&
      git init -q &&
      git add -A &&
      git -c user.name=t -c user.email=t@example.invalid commit -qm base &&
      mkdir -p .kantoku &&
      printf '%s\n' '{"at":"2026-12-01T00:00:00+09:00","failed":{}}' >.kantoku/merged-baseline.json
  )
}

run_fix() {
  w="$1"
  shift
  (
    cd "${w}" &&
      SAMPLE_CLI_FULL=1 PATH="${ROOT}/Daihon/examples/sample-project:${PATH}" \
        "${KANTOKU}" fix --scenario session-handoff --yes --no-model --max-retries 1 \
        --worker "cmd:touch fixed.txt" "$@"
  )
}

fail=0

# 1 回目: --json なし
prepare "${d}/w1" || { echo "NG: 1 つ目の写しの準備に失敗" >&2; exit 1; }
code1=0
run_fix "${d}/w1" >"${d}/out.txt" 2>"${d}/err1.txt" || code1=$?
if [ "${code1}" -ne 0 ]; then
  echo "NG: kantoku fix（--json なし）の終了コードが ${code1}" >&2
  fail=1
else
  echo "OK: kantoku fix（--json なし）の終了コードが 0"
fi

# 2 回目: 別の写しで --json 付き
prepare "${d}/w2" || { echo "NG: 2 つ目の写しの準備に失敗" >&2; exit 1; }
code2=0
run_fix "${d}/w2" --json >"${d}/out.json" 2>"${d}/err2.txt" || code2=$?
if [ "${code2}" -ne 0 ]; then
  echo "NG: kantoku fix（--json 付き）の終了コードが ${code2}" >&2
  fail=1
else
  echo "OK: kantoku fix（--json 付き）の終了コードが 0"
fi

# 標準出力の検査
grep -v '^[[:space:]]*$' "${d}/out.txt" >"${d}/nonempty.txt" || true
n="$(wc -l <"${d}/nonempty.txt" | tr -d ' ')"
if [ "${n}" -lt 1 ]; then
  echo "NG: 標準出力に空でない行が無い" >&2
  fail=1
else
  last="$(sed -n "${n}p" "${d}/nonempty.txt")"
  case "${last}" in
    "判定: merge してよい"*) echo "OK: 最後の空でない行が「判定: merge してよい」で始まる" ;;
    *) echo "NG: 最後の空でない行が「判定: merge してよい」で始まらない: ${last}" >&2; fail=1 ;;
  esac

  # それより前（最後の空でない行を除く）
  head -n "$((n - 1))" "${d}/nonempty.txt" >"${d}/before.txt"
  if grep -F '通っていた' "${d}/before.txt" | grep -F 'session-handoff/s1-c2' | grep -q -F '今回'; then
    echo "OK: 「通っていた」「session-handoff/s1-c2」「今回」をどれも含む行がある"
  else
    echo "NG: 「通っていた」「session-handoff/s1-c2」「今回」をどれも含む行が無い" >&2
    grep -F '通っていた' "${d}/before.txt" >&2 || true
    fail=1
  fi
  if grep -q -F '直す前から通っている' "${d}/before.txt"; then
    echo "OK: 「直す前から通っている」を含む行がある"
  else
    echo "NG: 「直す前から通っている」を含む行が無い" >&2
    fail=1
  fi
fi

# JSON の検査
want='{"passed_before":["session-handoff/s1-c2"],"passed_before_new":["session-handoff/s1-c2"]}'
got="$(jq -c '{passed_before, passed_before_new}' "${d}/out.json" 2>"${d}/jqerr.txt")" || got="(jq が失敗: $(cat "${d}/jqerr.txt"))"
if [ "${got}" = "${want}" ]; then
  echo "OK: JSON の {passed_before, passed_before_new} が ${want}"
else
  echo "NG: JSON の {passed_before, passed_before_new} が ${got}（期待は ${want}）" >&2
  fail=1
fi

if [ "${fail}" -ne 0 ]; then
  echo "--- 標準出力（--json なし） ---" >&2
  cat "${d}/out.txt" >&2
fi
exit "${fail}"
