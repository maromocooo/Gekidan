#!/usr/bin/env bash
# daihon-check: daemon-wait-sakka/s3-c1
# def-hash: sha256:198f22b13b35acf19d0bc4299a96afdbc1507849047d9f27bafcf411ba594330
# Kantoku/README.md と Kantoku/README.ja.md に、sakka-writing.json と daemon/デーモン を含む段落があり、
# README.md のコードブロックの外にひらがな・カタカナが無いことを確かめる。

en="Kantoku/README.md"
ja="Kantoku/README.ja.md"

if ! command -v python3 >/dev/null 2>&1; then
  echo "python3 が無いので確かめられない" >&2
  exit 77
fi

for f in "${en}" "${ja}"; do
  if [ ! -f "${f}" ]; then
    echo "NG: ${f} が無い"
    exit 1
  fi
done

python3 -I - "${en}" "${ja}" <<'PY'
import re, sys

en_path, ja_path = sys.argv[1], sys.argv[2]
ok = True

def read(p):
    with open(p, encoding="utf-8") as fh:
        return fh.read()

def paragraphs(text):
    paras, cur = [], []
    for line in text.splitlines():
        if line.strip() == "":
            if cur:
                paras.append("\n".join(cur))
                cur = []
        else:
            cur.append(line)
    if cur:
        paras.append("\n".join(cur))
    return paras

for p in (en_path, ja_path):
    text = read(p)
    found = any(
        "sakka-writing.json" in para and ("daemon" in para or "デーモン" in para)
        for para in paragraphs(text)
    )
    if not found:
        print("NG: " + p + " に sakka-writing.json と daemon（またはデーモン）をどちらも含む段落が無い")
        ok = False

# README.md のコードブロック（``` か ~~~ の囲み）の外のひらがな・カタカナ
kana = re.compile("[぀-ゟ゠-ヿㇰ-ㇿｦ-ﾟ]")
fence = None
bad = []
for no, line in enumerate(read(en_path).splitlines(), 1):
    m = re.match(r"^\s{0,3}(`{3,}|~{3,})", line)
    if fence is None:
        if m:
            fence = m.group(1)
            continue
        if kana.search(line):
            bad.append((no, line))
    else:
        if m and m.group(1)[0] == fence[0] and len(m.group(1)) >= len(fence) \
                and line.strip().strip(fence[0]) == "":
            fence = None
if bad:
    no, line = bad[0]
    print("NG: " + en_path + " のコードブロックの外にひらがなかカタカナがある（" + str(len(bad)) + " 行。最初は " + str(no) + " 行目: " + line.strip()[:80] + "）")
    ok = False

sys.exit(0 if ok else 1)
PY
rc=$?
exit "${rc}"
