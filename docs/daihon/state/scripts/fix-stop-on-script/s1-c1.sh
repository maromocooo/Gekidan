#!/usr/bin/env bash
# daihon-check: fix-stop-on-script/s1-c1
# def-hash: sha256:a8fa2aca86a72a7680b0293296f097ed2d664b32d7836e2cf4123d0d09d25a9d
# 見本の台本を一時フォルダに写して kantoku fix --dry-run でタスクを起票し、
# タスクに開発役の報告の「原因」の欄（必ず書くこと・書き方・製品／台本／分からないの意味）があるか確かめる。
set -u

export PATH="${HOME}/Gekidan/.tools/bin:${HOME}/.cargo/bin:${PATH}"

root="$(pwd)"
src="${root}/Daihon/examples/v2"
if ! command -v kantoku >/dev/null 2>&1; then echo "kantoku が見つからない"; exit 77; fi
if ! command -v git >/dev/null 2>&1; then echo "git が見つからない"; exit 77; fi
if [ ! -d "${src}" ]; then echo "Daihon/examples/v2 が見つからない"; exit 77; fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT
w="${d}/try-fixstop1"
cp -R "${src}" "${w}" || exit 1
cd "${w}" || exit 1
git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base || exit 1

out="$(KANTOKU_WORKER=none kantoku fix --root . --scenario session-handoff --dry-run 2>&1)"
code=$?
echo "${out}"
if [ "${code}" -ne 0 ]; then echo "NG: kantoku fix --dry-run の終了コードが ${code}"; exit 1; fi

set -- .kantoku/tasks/*-session-handoff.md
if [ ! -f "$1" ]; then echo "NG: session-handoff のタスクが起票されていない"; exit 1; fi
task="$(cat "$@")"

fail=0
ng() { echo "NG: $1"; fail=1; }

# 1. 報告に原因の欄を必ず書くこと
printf '%s\n' "${task}" | grep -E '原因' | grep -qE '必ず|必須' \
  || ng "報告に原因の欄を必ず書くことが書かれていない"

# 2. 書き方（原因の行の書き方の例。コードの書式で示された行）
printf '%s\n' "${task}" | grep -E '原因|CAUSE' | grep -q '`' \
  || ng "原因の欄の書き方（例の行）が書かれていない"

# 3. 3 つの値
for v in 製品 台本 分からない; do
  printf '%s\n' "${task}" | grep -q -- "${v}" || ng "値「${v}」が書かれていない"
done

# 4. 台本の意味: チェックの定義・再実行用スクリプト・試験台の原本と製品が食い違い、製品を直しても通らない
#    「直しても通らない」の行の前後 4 行の中に、台本・チェックの定義・再実行用スクリプト・原本がそろっているか
meaning="$(printf '%s\n' "${task}" | awk '
  { line[NR] = $0 }
  END {
    for (i = 1; i <= NR; i++) {
      if (index(line[i], "直しても通らない") > 0) {
        s = ""
        for (j = i - 4; j <= i + 4; j++) if (j >= 1 && j <= NR) s = s "\n" line[j]
        if (index(s, "台本") && index(s, "チェックの定義") && index(s, "再実行用スクリプト") && index(s, "原本") && index(s, "食い違")) { print "ok"; exit }
      }
    }
  }')"
[ "${meaning}" = "ok" ] \
  || ng "値「台本」の意味（チェックの定義・再実行用スクリプト・試験台の原本と製品が食い違っていて、製品を直しても通らない）が書かれていない"

if [ "${fail}" -ne 0 ]; then exit 1; fi
echo "OK: タスクに原因の欄（必ず書くこと・書き方・製品／台本／分からないの意味）がある"
exit 0
