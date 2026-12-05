#!/usr/bin/env bash
# daihon-check: fix-git-moves/s1-c2
# def-hash: sha256:9c863624a615106299f60cddefd5a24fbdb52be73599c525abea27fd1050fcb1
# 偽の開発役が git stash を打って戻さない修正ループを、--json なしと --json 付きで
# 別の写しで回し、締めに stash の数の前後（0 と 1）が出ること、git_moves に出ることを確かめる。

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
touch fixed.txt
EOF

prepare() {
  local w="$1"
  cp -R "${ROOT}/Daihon/examples/v2" "${w}" &&
    (cd "${w}" && echo base > notes.txt && git init -q && git add -A &&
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

# 1 回目: --json なし（終了コードは期待にないので見ない）
if ! prepare "${D}/w"; then
  echo "準備（1 つめの写し）に失敗した" >&2
  exit 1
fi
code=0
run_fix "${D}/w" >"${D}/out.txt" 2>"${D}/err.txt" || code=$?
echo "情報: --json なしの終了コード ${code}"
last="$(grep -v '^[[:space:]]*$' "${D}/out.txt" | tail -n 1)"
case "${last}" in
  "判定:"*) echo "OK: 最後の空でない行: ${last}" ;;
  *)
    echo "NG: 最後の空でない行が「判定:」で始まらない: ${last}" >&2
    fail=1
    ;;
esac
# 最後の空でない行より前に stash と 0 と 1 をどれも含む行があるか
lastno="$(grep -n -v '^[[:space:]]*$' "${D}/out.txt" | tail -n 1 | cut -d: -f1)"
before=""
if [ -n "${lastno}" ] && [ "${lastno}" -gt 1 ]; then
  before="$(head -n "$((lastno - 1))" "${D}/out.txt" | grep -F 'stash' | grep -F '0' | grep -F '1' || true)"
fi
if [ -n "${before}" ]; then
  echo "OK: 判定の行より前に stash と 0 と 1 を含む行がある: ${before}"
else
  echo "NG: 判定の行より前に stash と 0 と 1 をどれも含む行がない" >&2
  fail=1
fi

# 2 回目: 別の写しで --json 付き
if ! prepare "${D}/w2"; then
  echo "準備（2 つめの写し）に失敗した" >&2
  exit 1
fi
code=0
run_fix "${D}/w2" --json >"${D}/out.json" 2>"${D}/err2.txt" || code=$?
echo "情報: --json 付きの終了コード ${code}"
if ! jq -e . "${D}/out.json" >/dev/null 2>&1; then
  echo "NG: --json の出力が JSON として読めない" >&2
  fail=1
else
  got="$(jq -c '[(.git_moves // empty)[] | {repo, stash_before, stash_after}]' "${D}/out.json" 2>/dev/null || true)"
  want='[{"repo":".","stash_before":0,"stash_after":1}]'
  if [ "${got}" = "${want}" ]; then
    echo "OK: git_moves の要約: ${got}"
  else
    echo "NG: git_moves の要約が ${want} ではない: ${got:-（git_moves が無い）}" >&2
    fail=1
  fi
fi

exit "${fail}"
