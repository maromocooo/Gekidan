#!/usr/bin/env bash
# daihon-check: fix-queue-request/s2-c2
# def-hash: sha256:6cb936e4e143bc83149fa77b30d31979aea1e1d0e3879d993752773680aac36d
# 名指しなしの kantoku fix --dry-run が、順番待ちが空なら落ちている session-handoff を、
# session-start を「作る」で入れたあとは session-start を選ぶことを確かめる。

if [ -n "${DAIHON_AGENT:-}" ]; then
  echo "目印 DAIHON_AGENT のあるシェルでは確かめられない（目印の無いシェルが要る）"
  exit 77
fi

ROOT="$(pwd)"
if [ ! -x "${ROOT}/.tools/bin/kantoku" ] || [ ! -d "${ROOT}/Daihon/examples/v2" ]; then
  echo "kantoku の実行ファイルか見本 Daihon/examples/v2 が無い"
  exit 77
fi

D="$(mktemp -d)"
trap 'rm -rf "${D}"' EXIT

cp -R "${ROOT}/Daihon/examples/v2" "${D}/w" || { echo "NG: 見本を写せない"; exit 1; }
cd "${D}/w" || { echo "NG: 写した見本に入れない"; exit 1; }
git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base \
  || { echo "NG: 写した見本で git の準備ができない"; exit 1; }
PATH="${ROOT}/.tools/bin:${PATH}"
export PATH

TASKS="${D}/w/.kantoku/tasks"
fail=0

# 選ばれたシナリオが X か: 標準出力の「シナリオ: X」の行か、タスクのファイル名で分かる
picked() {
  local out="$1" sc="$2"
  if grep -Eq "シナリオ: ${sc}( |$)" "${out}"; then
    return 0
  fi
  if ls "${TASKS}" 2>/dev/null | grep -Eq -- "-${sc}\.md$"; then
    return 0
  fi
  return 1
}

# 1 回目（順番待ちは空）
kantoku fix --dry-run > "${D}/before.txt"
code1=$?
if ! picked "${D}/before.txt" "session-handoff"; then
  echo "NG: 1 回目の修正ループが session-handoff を選んでいない（exit=${code1}）: $(head -n 3 "${D}/before.txt" | tr '\n' ' ')"
  fail=1
fi

# できたタスクのファイルを消す
if [ -d "${TASKS}" ]; then
  find "${TASKS}" -type f -delete
fi

kantoku fix --enqueue session-start > "${D}/enqueue.txt" 2>&1
code_e=$?

# 2 回目
kantoku fix --dry-run > "${D}/after.txt"
code2=$?
if ! picked "${D}/after.txt" "session-start"; then
  echo "NG: 2 回目の修正ループが session-start を選んでいない（enqueue exit=${code_e}、dry-run exit=${code2}）: $(head -n 3 "${D}/after.txt" | tr '\n' ' ')"
  fail=1
fi

listing="$(ls "${TASKS}" 2>/dev/null)"
echo "ls .kantoku/tasks/:"
echo "${listing}"
if echo "${listing}" | grep -q "session-handoff"; then
  echo "NG: 2 回目に session-handoff を対象にしたタスクのファイルができている: $(echo "${listing}" | grep session-handoff | tr '\n' ' ')"
  fail=1
fi

exit "${fail}"
