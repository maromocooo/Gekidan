#!/usr/bin/env bash
# daihon-check: new-approve-commit/s3-c2
# def-hash: sha256:cad5a6669ce7037926a0392878a21c41dfbfe2d15c66f334b880cf2a135a3ad6
# be63a50 と今の README.md・README.ja.md で、scripts/build-tools.sh を含む最初の
# コードブロックの中身が同じか、今の README.md のコードブロックの外にひらがな・カタカナが無いかを見る。
set -u

if ! command -v python3 >/dev/null 2>&1; then
  echo "python3 が無いので確かめられない"
  exit 77
fi
if ! git cat-file -e be63a50 2>/dev/null; then
  echo "commit be63a50 が無いので確かめられない"
  exit 77
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

git show be63a50:README.md > "${d}/old.md" || { echo "NG: git show be63a50:README.md が失敗した"; exit 1; }
git show be63a50:README.ja.md > "${d}/old.ja.md" || { echo "NG: git show be63a50:README.ja.md が失敗した"; exit 1; }
[ -f README.md ] || { echo "NG: README.md が無い"; exit 1; }
[ -f README.ja.md ] || { echo "NG: README.ja.md が無い"; exit 1; }

cat > "${d}/check.py" <<'PY'
import sys

def blocks(path):
    """行頭の ``` で囲まれたコードブロックの中身の一覧と、外の行の一覧を返す"""
    out, outside, cur, inside = [], [], None, False
    with open(path, encoding="utf-8") as f:
        for line in f.read().split("\n"):
            if line.startswith("```"):
                if inside:
                    out.append("\n".join(cur))
                    cur, inside = None, False
                else:
                    cur, inside = [], True
                continue
            if inside:
                cur.append(line)
            else:
                outside.append(line)
    return out, outside

def first_with(path, needle):
    bs, _ = blocks(path)
    for b in bs:
        if needle in b:
            return b
    return None

needle = "scripts/build-tools.sh"
d = sys.argv[1]
ng = []
for old, new in (("old.md", "README.md"), ("old.ja.md", "README.ja.md")):
    o = first_with(d + "/" + old, needle)
    n = first_with(new, needle)
    if o is None:
        ng.append("be63a50 の " + new + " に " + needle + " を含むコードブロックが無い")
    elif n is None:
        ng.append("今の " + new + " に " + needle + " を含むコードブロックが無い")
    elif o != n:
        ng.append(new + " の " + needle + " を含む最初のコードブロックの中身が be63a50 と違う")

def is_kana(c):
    cp = ord(c)
    return (0x3040 <= cp <= 0x309F or 0x30A0 <= cp <= 0x30FF
            or 0x31F0 <= cp <= 0x31FF or 0xFF66 <= cp <= 0xFF9D)

_, outside = blocks("README.md")
hits = []
for i, line in enumerate(outside):
    ks = [c for c in line if is_kana(c)]
    if ks:
        hits.append("".join(ks[:5]))
if hits:
    ng.append("README.md のコードブロックの外にひらがな・カタカナがある（" + str(len(hits)) + " 行。例: " + hits[0] + "）")

for m in ng:
    print("NG: " + m)
sys.exit(1 if ng else 0)
PY

python3 -I "${d}/check.py" "${d}"
rc=$?
if [ "${rc}" -ne 0 ]; then
  exit 1
fi
echo "OK: 2 つの README とも build-tools.sh を含む最初のコードブロックが be63a50 と同じ。README.md のコードブロックの外にひらがな・カタカナは無い"
exit 0
