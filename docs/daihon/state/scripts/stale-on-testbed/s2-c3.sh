#!/usr/bin/env bash
# daihon-check: stale-on-testbed/s2-c3
# def-hash: sha256:96b4d9fd8adf71e8b737bcdb76a83c00f35e175dca2d249359494044f33823c8
# 原本の場所を testbed/ に決めた見本で、前の手順（s1-c1〜s2-c2）の状態を作り、
# daihon view で書き出したページからタグを外した view.txt の session-start の所を読む。
# s1-c1・s1-c2 が「通った」ではなく検証待ちと出て、理由として testbed/sample-cli が出ることを確かめる。
set -u
export PATH="${HOME}/Gekidan/.tools/bin:${HOME}/.cargo/bin:${PATH}"
root="$(pwd)"
examples="${root}/Daihon/examples"
[ -d "${examples}/v2" ] || examples="${HOME}/Gekidan/Daihon/examples"
if [ ! -d "${examples}/v2" ] || [ ! -f "${examples}/sample-project/sample-cli" ]; then
  echo "見本（Daihon/examples）が見つからない"; exit 77
fi
for t in kantoku daihon git sed awk; do
  command -v "${t}" >/dev/null 2>&1 || { echo "${t} が見つからない"; exit 77; }
done

d="$(mktemp -d)"; trap 'rm -rf "${d}"' EXIT
w="${d}/try-stale-testbed"
cp -R "${examples}/v2" "${w}" || { echo "NG: 見本を写せない"; exit 1; }
cd "${w}" || exit 1
mkdir testbed && cp "${examples}/sample-project/sample-cli" testbed/ || { echo "NG: 試験台を写せない"; exit 1; }
# rerun-before-done で決めた書き方（Kantoku の README）: リポジトリのルートの .kantoku-guard.json
printf '{ "original_dirs": ["testbed"] }\n' > .kantoku-guard.json
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.invalid GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.invalid
git init -q && git add -A && git commit -qm base || { echo "NG: git の準備に失敗"; exit 1; }

# 前の手順（s1-c1）: 見張りで s1-c1・s1-c2 を通ったにしておく
watch_out="$(PATH="${PWD}/testbed:${PATH}" kantoku watch --once --force --no-model --scenario session-start 2>&1)"
for c in s1-c1 s1-c2; do
  if ! printf '%s\n' "${watch_out}" | grep -q "session-start/${c}: 通った"; then
    echo "${watch_out}"
    echo "NG: 前の手順の kantoku watch で session-start/${c} が通ったと出ない（前提が作れない）"; exit 1
  fi
done
# 前の手順（s1-c2）: 原本の場所の外にファイルを 1 つ足して commit
echo メモ > notes.txt && git add -A && git commit -qm notes || { echo "NG: notes.txt を commit できない"; exit 1; }
daihon status >/dev/null 2>&1
# 前の手順（s2-c1）: 試験台に 1 行足す（kantoku watch は走らせない）
echo '# 足した行' >> testbed/sample-cli || { echo "NG: 試験台に行を足せない"; exit 1; }
daihon status >/dev/null 2>&1
# 前の手順（s2-c2）: commit してから daihon status
git add -A && git commit -qm testbed || { echo "NG: 試験台の変更を commit できない"; exit 1; }
daihon status >/dev/null 2>&1

# このチェックの操作
if ! daihon view --out view.html >/dev/null 2>&1; then
  echo "NG: daihon view --out view.html が失敗した"; exit 1
fi
sed -e 's/<[^>]*>//g' view.html > view.txt || { echo "NG: view.txt を作れない"; exit 1; }

# session-start の所: 「P0 session-start · 」の見出しから、次のシナリオの見出し（「P<数字> <id> · 」）の前まで
block="$(awk '
  /^P[0-9] [^ ]+ · / { inb = ($2 == "session-start") ; if (inb) { print; next } }
  inb { print }' view.txt)"
if [ -z "${block}" ]; then
  echo "NG: view.txt に session-start の所が見つからない"; exit 1
fi
printf '%s\n' "${block}"

ok=0
for c in s1-c1 s1-c2; do
  lines="$(printf '%s\n' "${block}" | grep -- "ID: ${c}" || true)"
  if [ -z "${lines}" ]; then
    echo "NG: view.txt の session-start の所に ${c} が出ない"; ok=1; continue
  fi
  if ! printf '%s\n' "${lines}" | grep -q '^検証待ち'; then
    st="$(printf '%s\n' "${lines}" | head -n 1 | awk '{ print $1 }')"
    echo "NG: view.txt の session-start の所で ${c} が検証待ちと出ない（出ている状態: ${st}）"; ok=1
  fi
done
if ! printf '%s\n' "${block}" | grep -q 'testbed/sample-cli'; then
  echo "NG: view.txt の session-start の所に、検証待ちの理由として testbed/sample-cli が出ない"; ok=1
fi
exit "${ok}"
