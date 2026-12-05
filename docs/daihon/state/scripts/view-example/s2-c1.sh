#!/usr/bin/env bash
# daihon-check: view-example/s2-c1
# def-hash: sha256:0b1e58996d6036c7169b0fd0faabe5853f07277a91232215a4532533a1188443
# README.md と README.ja.md の Quick start の節を確かめる。
set -u

if ! command -v python3 >/dev/null 2>&1; then
  echo "SKIP: python3 がありません"
  exit 77
fi

for f in README.md README.ja.md; do
  if [ ! -f "${f}" ]; then
    echo "NG: ${f} がありません"
    exit 1
  fi
done

python3 -I - README.md README.ja.md <<'PY'
import re, sys

def section(path):
    with open(path, encoding="utf-8") as fh:
        lines = fh.read().split("\n")
    out, inside, fence = [], False, False
    for line in lines:
        if not inside:
            if re.match(r"^## Quick start\s*$", line):
                inside = True
            continue
        if line.lstrip().startswith("```"):
            fence = not fence
        elif not fence and line.startswith("## "):
            break
        out.append(line)
    return inside, out

def split_blocks(lines):
    outside, blocks, cur, fence = [], [], None, False
    for line in lines:
        if line.lstrip().startswith("```"):
            if not fence:
                fence, cur = True, []
            else:
                fence = False
                blocks.append(cur)
                cur = None
            continue
        if fence:
            cur.append(line)
        else:
            outside.append(line)
    if fence and cur is not None:
        blocks.append(cur)
    return outside, blocks

kana = re.compile(r"[぀-ゟ゠-ヿㇰ-ㇿｦ-ﾟ]")
ok = True
for path in sys.argv[1:]:
    found, lines = section(path)
    if not found:
        print("NG: " + path + " に ## Quick start の節がありません")
        ok = False
        continue
    outside, blocks = split_blocks(lines)
    if len(blocks) != 1:
        print("NG: " + path + " の Quick start のコードブロックが 1 つではありません: " + str(len(blocks)))
        ok = False
    for b in blocks:
        for l in b:
            if "view-example" in l:
                print("NG: " + path + " のコードブロックに view-example があります: " + l)
                ok = False
    hits = [l for l in outside if "`scripts/view-example.sh`" in l]
    if not hits:
        print("NG: " + path + " のコードブロックの外に `scripts/view-example.sh` がインラインコードとして出ていません")
        ok = False
    else:
        print("OK: " + path + " のコードブロックの外に `scripts/view-example.sh` があります")
    if path == "README.md":
        for l in outside:
            if "scripts/view-example.sh" not in l:
                continue
            plain = re.sub(r"`[^`]*`", "", l)
            m = kana.search(plain)
            if m:
                print("NG: README.md の scripts/view-example.sh の行に、コードの外のひらがなかカタカナがあります: " + m.group(0))
                ok = False
        if ok:
            print("OK: README.md の scripts/view-example.sh の行に、コードの外のひらがなとカタカナはありません")
sys.exit(0 if ok else 1)
PY
rc=$?
if [ "${rc}" -ne 0 ]; then
  exit 1
fi
echo "OK: s2-c1"
exit 0
