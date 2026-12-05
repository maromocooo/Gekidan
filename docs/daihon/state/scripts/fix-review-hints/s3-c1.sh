#!/usr/bin/env bash
# daihon-check: fix-review-hints/s3-c1
# def-hash: sha256:af52cd762c61ffb96a6144944bf8cf81c83e66332552a171e39b66e77f8d87c4
# 見本の台本 v2 を一時フォルダに写して git に入れ、KANTOKU_WORKER=none で
# session-handoff の修正ループを --dry-run で回してタスクを起票させる。
# 起票されたタスク（.kantoku/tasks/*-session-handoff.md）の「## 変えてはいけないもの」の節に、
# 「- 」で始まり、要件・README・仕様書・テスト・台本をどれも含む行があることを確かめる。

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
if [ ! -d "${ROOT}/Daihon/examples/v2" ]; then
  echo "見本 Daihon/examples/v2 が見つからない" >&2
  exit 77
fi
command -v git >/dev/null 2>&1 || { echo "git が無い" >&2; exit 77; }

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

w="${d}/try-fixhints7"
cp -R "${ROOT}/Daihon/examples/v2" "${w}" || exit 1

code=0
(
  cd "${w}" &&
    git init -q &&
    git add -A &&
    git -c user.name=t -c user.email=t@example.invalid commit -qm base &&
    KANTOKU_WORKER=none "${KANTOKU}" fix --scenario session-handoff --dry-run >"${d}/out.txt" 2>"${d}/err.txt"
) || code=$?

if [ "${code}" -ne 0 ]; then
  echo "NG: 準備か kantoku fix --dry-run が終了コード ${code} で落ちた" >&2
  cat "${d}/out.txt" "${d}/err.txt" >&2
  exit 1
fi

found=0
for f in "${w}"/.kantoku/tasks/*-session-handoff.md; do
  [ -f "${f}" ] || continue
  found=1
  cat "${f}" >>"${d}/task.txt"
done
if [ "${found}" -ne 1 ]; then
  echo "NG: .kantoku/tasks/*-session-handoff.md が起票されていない" >&2
  cat "${d}/out.txt" >&2
  exit 1
fi

# 「## 変えてはいけないもの」の節（次の「## 」の見出しまで）を取り出す
awk -v h="## 変えてはいけないもの" '
  $0 == h { insec = 1; next }
  insec && /^## / { insec = 0 }
  insec { print }
' "${d}/task.txt" >"${d}/section.txt"

if [ ! -s "${d}/section.txt" ]; then
  echo "NG: タスクに「## 変えてはいけないもの」の節が無いか、中身が空" >&2
  cat "${d}/task.txt" >&2
  exit 1
fi

grep '^- ' "${d}/section.txt" |
  grep -F '要件' |
  grep -F 'README' |
  grep -F '仕様書' |
  grep -F 'テスト' |
  grep -F '台本' >"${d}/hit.txt" || true

hits="$(wc -l <"${d}/hit.txt" | tr -d ' ')"
if [ "${hits}" -ge 1 ]; then
  echo "OK: 「## 変えてはいけないもの」の節に、要件・README・仕様書・テスト・台本をどれも含む「- 」の行がある:"
  cat "${d}/hit.txt"
  exit 0
fi

echo "NG: 「## 変えてはいけないもの」の節に、「- 」で始まり要件・README・仕様書・テスト・台本をどれも含む行が無い" >&2
echo "--- 節の中身 ---" >&2
cat "${d}/section.txt" >&2
exit 1
