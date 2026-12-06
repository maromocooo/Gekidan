#!/usr/bin/env bash
# daihon-check: stuck-notify/s1-c1
# def-hash: sha256:803f9527e5afd43599438f127b9e8de3fee2ce2cb861b1a87e75c798681104e5
# kantoku notify --root . --test が決まった形の知らせを試験用の出力先に書くことを確かめる。
set -u

export PATH="$HOME/Gekidan/.tools/bin:$HOME/.cargo/bin:$PATH"

if ! command -v kantoku >/dev/null 2>&1; then
  echo "kantoku が見つからない" >&2
  exit 77
fi
src="$HOME/Gekidan/Daihon/examples/v2"
if [ ! -d "${src}" ]; then
  echo "見本 Daihon/examples/v2 が見つからない" >&2
  exit 77
fi

mkdir -p "$HOME/Gekidan/.tmp"
d="$(mktemp -d "$HOME/Gekidan/.tmp/try-stuck.XXXXXX")"
trap 'rm -rf "${d}"' EXIT

w="${d}/try-stuck"
cp -R "${src}" "${w}" || { echo "NG: 見本を写せない"; exit 1; }
cd "${w}" || { echo "NG: 写した先に入れない"; exit 1; }
git init -q && git add -A \
  && git -c user.name=kantoku-verify -c user.email=verify@example.invalid commit -qm base \
  || { echo "NG: git の準備に失敗した"; exit 1; }

out="$(kantoku notify --root . --test 2>&1)"
code=$?

ng=0
if [ "${code}" -ne 0 ]; then
  echo "NG: kantoku notify --test の終了コードが ${code}（0 ではない）"
  printf '%s\n' "${out}" | head -n 20
  exit 1
fi

# 出した先が .kantoku/notifications.jsonl（test-file）
if ! printf '%s\n' "${out}" | grep -F '出した先' | grep -F '.kantoku/notifications.jsonl' | grep -qF 'test-file'; then
  echo "NG: 出した先が .kantoku/notifications.jsonl（test-file）と出ない"
  ng=1
fi
if [ ! -s .kantoku/notifications.jsonl ]; then
  echo "NG: .kantoku/notifications.jsonl が書かれていない"
  ng=1
fi

# 見出しが順に並ぶ
res="$(printf '%s\n' "${out}" | awk '
  BEGIN {
    h[1] = "■ 止まっている"; h[2] = "■ 試したこと"; h[3] = "■ 原因の見立て";
    h[4] = "■ 選択肢"; h[5] = "■ 止まっている間も進んでいる作業"; n = 5; i = 1;
  }
  {
    line = $0
    if (i <= n && index(line, h[i]) == 1) {
      # 「■ 止まっている」は「■ 止まっている間も…」と区別する
      if (i == 1 && index(line, h[5]) == 1) next
      i++
    }
  }
  END { if (i <= n) print "missing:" h[i]; else print "ok" }
')"
if [ "${res}" != "ok" ]; then
  echo "NG: 本文の見出しが順に並ばない（${res#missing:} が見つからないか順番が違う）"
  ng=1
fi

# 各見出しの中身を取り出す（次の ■ 見出しまで）
section() {
  printf '%s\n' "${out}" | awk -v head="$1" '
    index($0, "■ ") == 1 { inside = (index($0, head) == 1 && length($0) >= length(head)); if (head == "■ 止まっている" && index($0, "■ 止まっている間") == 1) inside = 0; next }
    inside { print }
  '
}

# 試したこと: 各 1 行に → だめ:
tried="$(section '■ 試したこと' | grep -E '^[[:space:]]*[0-9]+\.')"
if [ -z "${tried}" ]; then
  echo "NG: ■ 試したこと に試したことの行がない"
  ng=1
elif printf '%s\n' "${tried}" | grep -vqF '→ だめ:'; then
  echo "NG: ■ 試したこと に → だめ: のない行がある"
  ng=1
fi

# 原因の見立て: 確からしさの %
if ! section '■ 原因の見立て' | grep -qE '確からしさ.*[0-9]+ ?%'; then
  echo "NG: ■ 原因の見立て に確からしさの % がない"
  ng=1
fi

# 選択肢: A〜C と影響
choices="$(section '■ 選択肢')"
for c in A B C; do
  if ! printf '%s\n' "${choices}" | grep -qE "^[[:space:]]*${c}\."; then
    echo "NG: ■ 選択肢 に ${c}. がない"
    ng=1
  fi
done
nimpact="$(printf '%s\n' "${choices}" | grep -cF '影響')"
if [ "${nimpact}" -lt 3 ]; then
  echo "NG: ■ 選択肢 に A〜C それぞれの影響が出ていない（影響の行が ${nimpact} 個）"
  ng=1
fi

if [ "${ng}" -ne 0 ]; then
  exit 1
fi
exit 0
