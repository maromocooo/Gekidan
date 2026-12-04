#!/usr/bin/env bash
# daihon-check: readme-own-project/s1-c2
# def-hash: sha256:964f2d12e1288763df3ba788a7ba623676852a3ea40d78cee1f41a9f5756ad59
# README.md の ## Project status の 1 つ目の箇条書きの並びに出てくるシナリオの id が、
# どれも daihon status --json で passed であることを確かめる。
set -u

if [ -d ".tools/bin" ]; then
  PATH="$(pwd)/.tools/bin:${PATH}"
fi
command -v daihon >/dev/null 2>&1 || { echo "daihon が見つからない"; exit 77; }
command -v python3 >/dev/null 2>&1 || { echo "python3 が見つからない"; exit 77; }
[ -f README.md ] || { echo "README.md が無い"; exit 1; }
[ -f docs/daihon/scenarios.md ] || { echo "docs/daihon/scenarios.md が無い"; exit 1; }

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

if ! daihon status --json > "${d}/status.json" 2> "${d}/status.err"; then
  echo "daihon status --json が失敗した"
  cat "${d}/status.err"
  exit 1
fi

cat > "${d}/check.py" <<'PY'
import json, re, sys

readme, scen, status = sys.argv[1], sys.argv[2], sys.argv[3]

# README.md の ## Project status の節（次の ## 見出しの手前まで）
lines = open(readme, encoding="utf-8").read().splitlines()
sec, inside = [], False
for ln in lines:
    if ln.startswith("## "):
        if inside:
            break
        if ln.strip() == "## Project status":
            inside = True
            continue
    if inside:
        sec.append(ln)
if not inside:
    print("README.md に ## Project status の節が無い")
    sys.exit(1)

# コードブロックの外の、- で始まる箇条書きの並び
groups, cur, in_code = [], None, False
for ln in sec:
    if ln.lstrip().startswith("```"):
        in_code = not in_code
        if cur is not None:
            groups.append(cur); cur = None
        continue
    if in_code:
        continue
    if ln.startswith("- "):
        if cur is None:
            cur = []
        cur.append(ln)
    elif cur is not None and ln.strip() != "" and ln[:1] in (" ", "\t"):
        cur.append(ln)  # 入れ子の項目や続きの行
    else:
        if cur is not None:
            groups.append(cur); cur = None
if cur is not None:
    groups.append(cur)

if not groups:
    print("Project status の節に箇条書きの並びが無い")
    sys.exit(1)

codes = []
for ln in groups[0]:
    codes += re.findall(r"`([^`]+)`", ln)

# docs/daihon/scenarios.md の ## シナリオ にあるシナリオの id
ids, inside = set(), False
for ln in open(scen, encoding="utf-8").read().splitlines():
    if ln.startswith("## "):
        inside = ln.strip() == "## シナリオ"
        continue
    if inside:
        m = re.match(r"^- `([^`]+)`", ln)
        if m:
            ids.add(m.group(1))

picked = []
for c in codes:
    c = c.strip()
    if c in ids and c not in picked:
        picked.append(c)
print("1 つ目の並びのインラインコード:", codes)
print("集めたシナリオの id:", picked)
if not picked:
    print("1 つ目の並びにシナリオの id が 1 つも無い")
    sys.exit(1)

data = json.load(open(status, encoding="utf-8"))
st = {s.get("id"): s.get("status") for s in data.get("scenarios", [])}
bad = 0
for i in picked:
    s = st.get(i)
    print(" ", i, "->", s)
    if s != "passed":
        bad += 1
if bad:
    print("passed でない id がある")
    sys.exit(1)
print("どれも passed")
PY

python3 -I "${d}/check.py" README.md docs/daihon/scenarios.md "${d}/status.json"
