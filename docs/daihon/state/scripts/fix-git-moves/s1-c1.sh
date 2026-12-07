#!/usr/bin/env bash
# daihon-check: fix-git-moves/s1-c1
# def-hash: sha256:212822faa1fe51b5fae4028e0df1b59116de60512fbe636e5651c49f9e047857
# 偽の開発役が git stash と git stash pop を続けて打つ修正ループを、--json なしと --json 付きで
# 別の写しで回し、締めに reset: moving to HEAD の行が出ること、git_moves に出ることを確かめる。
# 写しは commit の前に、fix-verdict-all-auto の s2-c1 の準備 H で session-handoff/s1-c1 を除く。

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
for t in git jq; do
  if ! command -v "${t}" >/dev/null 2>&1; then
    echo "${t} が見つからない" >&2
    exit 77
  fi
done
if [ ! -d "${ROOT}/Daihon/examples/v2" ] || [ ! -d "${ROOT}/Daihon/examples/sample-project" ]; then
  echo "Daihon/examples の見本が見つからない" >&2
  exit 77
fi

D="$(mktemp -d)"
trap 'rm -rf "${D}"' EXIT

cat >"${D}/worker.sh" <<'EOF'
echo more >> notes.txt
git stash -q
git stash pop -q
touch fixed.txt
EOF

# 準備 H: 写しの session-handoff から s1-c1 を、チェックの行・状態の記録・再実行用スクリプトの 3 つとも除く
prep_h() {
  local h
  h="$(mktemp -d "${D}/h.XXXXXX")" &&
    awk '/^- \[auto\] s1-c1:/{skip=1;next} skip&&/^  - /{next} {skip=0;print}' \
      daihon/scenarios/session-handoff.md >"${h}/sh.md" &&
    cp "${h}/sh.md" daihon/scenarios/session-handoff.md &&
    jq 'del(.checks["s1-c1"])' daihon/state/scenarios/session-handoff.json >"${h}/sh.json" &&
    cp "${h}/sh.json" daihon/state/scenarios/session-handoff.json &&
    rm -f daihon/state/scripts/session-handoff/s1-c1.sh
}

prepare() {
  local w="$1"
  cp -R "${ROOT}/Daihon/examples/v2" "${w}" &&
    (cd "${w}" && echo base > notes.txt && prep_h &&
      git init -q && git add -A &&
      git -c user.name=t -c user.email=t@example.invalid commit -qm base)
}

run_fix() {
  local w="$1"
  shift
  (cd "${w}" && SAMPLE_CLI_FULL=1 PATH="${ROOT}/Daihon/examples/sample-project:${PATH}" \
    "${KANTOKU}" fix --scenario session-handoff --yes --no-model --max-retries 1 \
    --worker "cmd:sh ${D}/worker.sh" "$@")
}

fail=0

# 1 回目: --json なし
if ! prepare "${D}/w"; then
  echo "NG: 準備（1 つめの写し）に失敗した" >&2
  exit 1
fi
code=0
run_fix "${D}/w" >"${D}/out.txt" 2>"${D}/err.txt" || code=$?
if [ "${code}" -ne 0 ]; then
  echo "NG: --json なしの終了コードが ${code}" >&2
  fail=1
fi
last="$(grep -v '^[[:space:]]*$' "${D}/out.txt" | tail -n 1)"
case "${last}" in
  "判定: merge してよい"*) echo "OK: 最後の空でない行: ${last}" ;;
  *)
    echo "NG: 最後の空でない行が「判定: merge してよい」で始まらない: ${last}" >&2
    fail=1
    ;;
esac
# 最後の空でない行より前に reset: moving to HEAD を含む行があるか
lastno="$(grep -n -v '^[[:space:]]*$' "${D}/out.txt" | tail -n 1 | cut -d: -f1)"
before=""
if [ -n "${lastno}" ] && [ "${lastno}" -gt 1 ]; then
  before="$(head -n "$((lastno - 1))" "${D}/out.txt" | grep -F 'reset: moving to HEAD' || true)"
fi
if [ -n "${before}" ]; then
  echo "OK: 判定の行より前に reset: moving to HEAD の行がある: ${before}"
else
  echo "NG: 判定の行より前に reset: moving to HEAD を含む行がない" >&2
  fail=1
fi

# 2 回目: 別の写しで --json 付き
if ! prepare "${D}/w2"; then
  echo "NG: 準備（2 つめの写し）に失敗した" >&2
  exit 1
fi
code=0
run_fix "${D}/w2" --json >"${D}/out.json" 2>"${D}/err2.txt" || code=$?
if [ "${code}" -ne 0 ]; then
  echo "NG: --json 付きの終了コードが ${code}" >&2
  fail=1
fi
if ! jq -e . "${D}/out.json" >/dev/null 2>&1; then
  echo "NG: --json の出力が JSON として読めない" >&2
  fail=1
else
  got="$(jq -c '[(.git_moves // empty)[] | {attempt, repo, stash_before, stash_after}]' "${D}/out.json" 2>/dev/null || true)"
  want='[{"attempt":1,"repo":".","stash_before":0,"stash_after":0}]'
  if [ "${got}" = "${want}" ]; then
    echo "OK: git_moves の要約: ${got}"
  else
    echo "NG: git_moves の要約が ${want} ではない: ${got:-（git_moves が無い）}" >&2
    fail=1
  fi
  if jq -e '[(.git_moves // [])[] | (.reflog // [])[] | strings | select(contains("reset: moving to HEAD"))] | length > 0' "${D}/out.json" >/dev/null 2>&1; then
    echo "OK: git_moves の reflog に reset: moving to HEAD がある"
  else
    echo "NG: git_moves の reflog に reset: moving to HEAD がない" >&2
    fail=1
  fi
fi

exit "${fail}"
