#!/usr/bin/env bash
# daihon-check: fix-hints-new-and-inline/s1-c2
# def-hash: sha256:9ed0171d04168fac523adf557e870cb638df538413dcb79cacad2056232b4812
# 見本の台本 v2 を一時フォルダに写し、commit の前に準備 H（session-handoff/s1-c1 を
# 定義・記録・再実行用スクリプトから除く）をしてから git に入れ、2 通りの準備で
# session-handoff の修正ループをモデルなし・決め打ちの開発役（touch fixed.txt）で回す。
#   A: commit のあとに .kantoku/merged-baseline.json（at = 2026-12-03）を書く
#   B: .kantoku/merged-baseline.json を書かない
# それぞれ --json なしと --json 付きを別の写しで回し、終了コード・最後の行・印・JSON を確かめる。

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

d1="$(mktemp -d)"
d2="$(mktemp -d)"
trap 'rm -rf "${d1}" "${d2}"' EXIT

# 写しを作り、準備 H をして git に入れる。2 つ目の引数が空でなければ、commit のあとで控えの at に使う
prepare() {
  w="$1"
  at="$2"
  h="$(mktemp -d "$(dirname "${w}")/h.XXXXXX")" || return 1
  cp -R "${ROOT}/Daihon/examples/v2" "${w}" || return 1
  (
    cd "${w}" &&
      awk '/^- \[auto\] s1-c1:/{skip=1;next} skip&&/^  - /{next} {skip=0;print}' daihon/scenarios/session-handoff.md >"${h}/sh.md" &&
      cp "${h}/sh.md" daihon/scenarios/session-handoff.md &&
      jq 'del(.checks["s1-c1"])' daihon/state/scenarios/session-handoff.json >"${h}/sh.json" &&
      cp "${h}/sh.json" daihon/state/scenarios/session-handoff.json &&
      rm -f daihon/state/scripts/session-handoff/s1-c1.sh &&
      git init -q &&
      git add -A &&
      git -c user.name=t -c user.email=t@example.invalid commit -qm base || exit 1
    if [ -n "${at}" ]; then
      mkdir -p .kantoku &&
        printf '{"at":"%s","failed":{}}\n' "${at}" >.kantoku/merged-baseline.json
    fi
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
want='{"passed_before":["session-handoff/s1-c2"],"passed_before_new":[]}'

# $1 = 一時フォルダ、$2 = 控えの at（空なら書かない）、$3 = 名前
check_case() {
  D="$1"
  at="$2"
  name="$3"
  local_fail=0

  # --json なし
  if ! prepare "${D}/w1" "${at}"; then
    echo "NG: ${name}: 1 つ目の写しの準備（準備 H と commit）に失敗"
    fail=1
    return
  fi
  code1=0
  run_fix "${D}/w1" >"${D}/out.txt" 2>"${D}/err1.txt" || code1=$?
  if [ "${code1}" -ne 0 ]; then
    echo "NG: ${name}: kantoku fix（--json なし）の終了コードが ${code1}"
    local_fail=1
  else
    echo "OK: ${name}: kantoku fix（--json なし）の終了コードが 0"
  fi

  # 別の写しで --json 付き
  if ! prepare "${D}/w2" "${at}"; then
    echo "NG: ${name}: 2 つ目の写しの準備（準備 H と commit）に失敗"
    fail=1
    return
  fi
  code2=0
  run_fix "${D}/w2" --json >"${D}/out.json" 2>"${D}/err2.txt" || code2=$?
  if [ "${code2}" -ne 0 ]; then
    echo "NG: ${name}: kantoku fix（--json 付き）の終了コードが ${code2}"
    local_fail=1
  else
    echo "OK: ${name}: kantoku fix（--json 付き）の終了コードが 0"
  fi

  # 標準出力の検査
  grep -v '^[[:space:]]*$' "${D}/out.txt" >"${D}/nonempty.txt" || true
  n="$(wc -l <"${D}/nonempty.txt" | tr -d ' ')"
  if [ "${n}" -lt 1 ]; then
    echo "NG: ${name}: 標準出力に空でない行が無い"
    local_fail=1
  else
    last="$(sed -n "${n}p" "${D}/nonempty.txt")"
    case "${last}" in
      "判定: merge してよい"*) echo "OK: ${name}: 最後の空でない行が「判定: merge してよい」で始まる" ;;
      *) echo "NG: ${name}: 最後の空でない行が「判定: merge してよい」で始まらない: ${last}"; local_fail=1 ;;
    esac
  fi

  grep -F '通っていた' "${D}/out.txt" | grep -F 'session-handoff/s1-c2' >"${D}/pb.txt" || true
  if [ -s "${D}/pb.txt" ]; then
    echo "OK: ${name}: 「通っていた」を含む行に session-handoff/s1-c2 がある"
    if grep -q -F '今回' "${D}/pb.txt"; then
      echo "NG: ${name}: 「通っていた」と session-handoff/s1-c2 を含む行に「今回」がある"
      local_fail=1
    else
      echo "OK: ${name}: その行に「今回」が無い"
    fi
  else
    echo "NG: ${name}: 「通っていた」と session-handoff/s1-c2 を含む行が無い"
    local_fail=1
  fi

  if grep -q -F '直す前から通っている' "${D}/out.txt"; then
    echo "NG: ${name}: 「直す前から通っている」を含む行がある"
    local_fail=1
  else
    echo "OK: ${name}: 「直す前から通っている」を含む行が無い"
  fi

  # JSON の検査
  got="$(jq -c '{passed_before, passed_before_new}' "${D}/out.json" 2>"${D}/jqerr.txt")" || got="(jq が失敗: $(cat "${D}/jqerr.txt"))"
  if [ "${got}" = "${want}" ]; then
    echo "OK: ${name}: JSON の {passed_before, passed_before_new} が ${want}"
  else
    echo "NG: ${name}: JSON の {passed_before, passed_before_new} が ${got}（期待は ${want}）"
    local_fail=1
  fi

  if [ "${local_fail}" -ne 0 ]; then
    fail=1
    echo "--- ${name}: 標準出力（--json なし） ---" >&2
    cat "${D}/out.txt" >&2
    echo "--- ${name}: 標準エラー（--json なし） ---" >&2
    cat "${D}/err1.txt" >&2
  fi
}

check_case "${d1}" "2026-12-03T00:00:00+09:00" "控えの at が 2026-12-03"
check_case "${d2}" "" "控えなし"

exit "${fail}"
