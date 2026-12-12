#!/usr/bin/env bash
# daihon-check: decision-merged-by-hand/s3-c2
# def-hash: sha256:81e0c8fb7a66ac2bc9e89b2ab53945bab44a573ba042055b9ae46f7199be4474
# Kantoku の 2f6e6a0 から今までの crates の差分で、テストのコードの行
# （tests/ の下の .rs、#[cfg(test)] の mod の中、#[test] の関数の中）が消えた・書き換わった行が無いこと、
# 2f6e6a0 にあった #[test] の関数の名前が今も全部残っていること、#[ignore] を足した行が無いことを確かめる。
# ただし、オーナーが kantoku-prompt-not-arg の Q-e で認めた、偽のエージェントが頼みを読む 8 行
# （決まったファイルで消えた決まった行。前後の空白を除いて比べ、そのファイルで各 1 回だけ）は数えない。
set -u

base=2f6e6a0

if ! command -v git >/dev/null 2>&1; then
  echo "git がありません" >&2
  exit 77
fi
if ! command -v python3 >/dev/null 2>&1; then
  echo "python3 がありません" >&2
  exit 77
fi
if ! git -C Kantoku rev-parse --verify -q "${base}^{commit}" >/dev/null; then
  echo "NG: Kantoku に ${base} の commit が見つからない"
  exit 1
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

# 差分（文脈なし。消えた行は 2f6e6a0 のファイルの行番号で見る）
if ! git -C Kantoku diff --no-color --no-ext-diff -U0 "${base}" -- crates > "${d}/diff.txt"; then
  echo "NG: git -C Kantoku diff ${base} -- crates が失敗した"
  exit 1
fi

# 2f6e6a0 と今（作業ツリー）の crates の .rs の一覧
git -C Kantoku ls-tree -r --name-only "${base}" -- crates | grep '\.rs$' > "${d}/base_files.txt" || true
git -C Kantoku ls-files -co --exclude-standard -- crates | grep '\.rs$' > "${d}/cur_files.txt" || true

cat > "${d}/check.py" <<'PY'
import re
import subprocess
import sys

base, tmp = sys.argv[1], sys.argv[2]
REPO = "Kantoku"


def git_show(path):
    r = subprocess.run(["git", "-C", REPO, "show", base + ":" + path], capture_output=True)
    if r.returncode != 0:
        return None
    return r.stdout.decode("utf-8", "replace")


def cur_text(path):
    try:
        with open(REPO + "/" + path, "rb") as f:
            return f.read().decode("utf-8", "replace")
    except OSError:
        return None


def mask(src):
    """コメント・文字列・文字の中身を空白にする（改行は残す）。"""
    out = list(src)
    n = len(src)
    i = 0

    def blank(a, b):
        for k in range(a, b):
            if out[k] != "\n":
                out[k] = " "

    while i < n:
        c = src[i]
        if c == "/" and i + 1 < n and src[i + 1] == "/":
            j = src.find("\n", i)
            j = n if j < 0 else j
            blank(i, j)
            i = j
            continue
        if c == "/" and i + 1 < n and src[i + 1] == "*":
            depth = 1
            j = i + 2
            while j < n and depth > 0:
                if src.startswith("/*", j):
                    depth += 1
                    j += 2
                elif src.startswith("*/", j):
                    depth -= 1
                    j += 2
                else:
                    j += 1
            blank(i, j)
            i = j
            continue
        # 生の文字列 r"..." r#"..."# br"..."
        m = re.match(r'(?:b|c)?r(#*)"', src[i:i + 300])
        if m and (i == 0 or not (src[i - 1].isalnum() or src[i - 1] == "_")):
            hashes = m.group(1)
            end = '"' + hashes
            j = src.find(end, i + m.end())
            j = n if j < 0 else j + len(end)
            blank(i + m.end(), max(i + m.end(), j - len(end)))
            i = j
            continue
        if c == '"':
            j = i + 1
            while j < n and src[j] != '"':
                j += 2 if src[j] == "\\" else 1
            blank(i + 1, min(j, n))
            i = j + 1
            continue
        if c == "'":
            # 文字か寿命か
            if i + 1 < n and src[i + 1] == "\\":
                j = i + 2
                while j < n and src[j] != "'":
                    j += 2 if src[j] == "\\" else 1
                blank(i + 1, min(j, n))
                i = j + 1
                continue
            if i + 2 < n and src[i + 2] == "'":
                blank(i + 1, i + 2)
                i += 3
                continue
            i += 1
            continue
        i += 1
    return "".join(out)


ATTR_TEST = re.compile(r"#\s*\[\s*test\s*\]")
ATTR_CFG_TEST = re.compile(r"#\s*\[\s*cfg\s*\(\s*test\s*\)\s*\]")


def skip_attrs_ws(m, pos):
    """空白と、続く属性（#[...]）を読み飛ばす。"""
    n = len(m)
    while True:
        while pos < n and m[pos].isspace():
            pos += 1
        if m.startswith("#[", pos) or re.match(r"#\s*\[", m[pos:pos + 10] if pos < n else ""):
            j = m.find("[", pos)
            depth = 0
            k = j
            while k < n:
                if m[k] == "[":
                    depth += 1
                elif m[k] == "]":
                    depth -= 1
                    if depth == 0:
                        break
                k += 1
            pos = k + 1
            continue
        return pos


def match_brace(m, open_pos):
    depth = 0
    k = open_pos
    n = len(m)
    while k < n:
        if m[k] == "{":
            depth += 1
        elif m[k] == "}":
            depth -= 1
            if depth == 0:
                return k
        k += 1
    return n - 1


def line_of(src, pos, starts):
    # starts: 各行の先頭の位置（0 始まり）。返すのは 1 始まりの行番号。
    lo, hi = 0, len(starts) - 1
    while lo < hi:
        mid = (lo + hi + 1) // 2
        if starts[mid] <= pos:
            lo = mid
        else:
            hi = mid - 1
    return lo + 1


def analyze(src):
    """テストのコードの行（1 始まり）の集合と、#[test] の関数の名前の一覧を返す。"""
    m = mask(src)
    starts = [0] + [i + 1 for i, ch in enumerate(src) if ch == "\n"]
    lines = set()
    names = []
    vis = r"(?:pub(?:\s*\([^)]*\))?\s+)?"
    for a in ATTR_CFG_TEST.finditer(m):
        p = skip_attrs_ws(m, a.end())
        mm = re.match(vis + r"mod\s+([A-Za-z_][A-Za-z0-9_]*)\s*\{", m[p:p + 400])
        if mm:
            ob = p + mm.end() - 1
            cb = match_brace(m, ob)
            for ln in range(line_of(src, a.start(), starts), line_of(src, cb, starts) + 1):
                lines.add(ln)
    for a in ATTR_TEST.finditer(m):
        p = skip_attrs_ws(m, a.end())
        mm = re.match(vis + r"(?:(?:const|async|unsafe)\s+|extern\s+(?:\"[^\"]*\"\s+)?)*fn\s+([A-Za-z_][A-Za-z0-9_]*)", m[p:p + 400])
        if not mm:
            continue
        names.append(mm.group(1))
        ob = m.find("{", p + mm.end())
        if ob < 0:
            continue
        cb = match_brace(m, ob)
        for ln in range(line_of(src, a.start(), starts), line_of(src, cb, starts) + 1):
            lines.add(ln)
    return lines, names


def is_tests_path(path):
    return path.endswith(".rs") and "/tests/" in "/" + path


ng = []

# 1. 2f6e6a0 にあった #[test] の関数の名前が、今も同じファイルに残っているか
with open(tmp + "/base_files.txt") as f:
    base_files = [l.strip() for l in f if l.strip()]
with open(tmp + "/cur_files.txt") as f:
    cur_files = set(l.strip() for l in f if l.strip())

base_cache = {}
total_base_names = 0
missing = []
for path in base_files:
    bsrc = git_show(path)
    if bsrc is None:
        continue
    blines, bnames = analyze(bsrc)
    base_cache[path] = (bsrc, blines)
    total_base_names += len(bnames)
    if not bnames:
        continue
    csrc = cur_text(path) if path in cur_files else None
    cnames = analyze(csrc)[1] if csrc is not None else []
    rest = list(cnames)
    for nm in bnames:
        if nm in rest:
            rest.remove(nm)
        else:
            missing.append(path + "::" + nm)
if missing:
    ng.append("2f6e6a0 にあったテストが今は無い: " + ", ".join(missing[:10]) + (" ほか" if len(missing) > 10 else ""))

# 2. 差分のうち、テストのコードで消えた行（書き換わった行を含む）が無いか。#[ignore] を足した行が無いか
removed_test = []
ignore_added = []
exempted = []

# オーナーが Q-e で認めた 8 行（ファイルごとに、消えた行の中身。前後の空白を除いて比べ、各 1 回だけ）
_L1 = 'for a in "$@"; do last="$a"; done'
_L2 = 'prompt="${{last#--print=}}"'
EXEMPT = {
    "crates/kantoku-core/tests/common/e2e.rs": [_L1, _L2],
    "crates/kantoku-core/tests/parallel_parts.rs": [_L1, _L2],
    "crates/kantoku-core/tests/clarify_and_notify.rs": [_L1, _L2],
    "crates/kantoku-core/tests/phase1_capabilities.rs": [
        'let worker_script = r##"for a in "$@"; do last="$a"; done',
        'prompt="${last#--print=}"',
    ],
}
exempt_left = {k: list(v) for k, v in EXEMPT.items()}
cur_path = None
old_path = None
oldln = 0
with open(tmp + "/diff.txt", encoding="utf-8", errors="replace") as f:
    for raw in f:
        line = raw.rstrip("\n")
        if line.startswith("diff --git "):
            cur_path = None
            old_path = None
            continue
        if line.startswith("--- "):
            p = line[4:]
            old_path = None if p == "/dev/null" else p[2:] if p.startswith("a/") else p
            continue
        if line.startswith("+++ "):
            p = line[4:]
            cur_path = None if p == "/dev/null" else p[2:] if p.startswith("b/") else p
            continue
        if line.startswith("@@"):
            mm = re.match(r"@@ -(\d+)(?:,(\d+))? \+(\d+)(?:,(\d+))? @@", line)
            oldln = int(mm.group(1)) if mm else 0
            # -U0 で消えた行が 0 行のときは old の開始番号はその前の行。消えた行は無いので気にしない
            continue
        if line.startswith("-"):
            if old_path and old_path.endswith(".rs"):
                is_test = is_tests_path(old_path)
                if not is_test:
                    if old_path not in base_cache:
                        bsrc = git_show(old_path)
                        base_cache[old_path] = (bsrc, analyze(bsrc)[0] if bsrc is not None else set())
                    is_test = oldln in base_cache[old_path][1]
                body = line[1:].strip()
                if is_test and body in exempt_left.get(old_path, []):
                    exempt_left[old_path].remove(body)
                    exempted.append("%s:%d" % (old_path, oldln))
                elif is_test:
                    removed_test.append("%s:%d: %s" % (old_path, oldln, line[1:].strip()[:80]))
            oldln += 1
            continue
        if line.startswith("+"):
            if re.search(r"#\s*!?\s*\[\s*ignore\b", line[1:]):
                ignore_added.append("%s: %s" % (cur_path, line[1:].strip()[:80]))
            continue

if total_base_names == 0:
    ng.append("2f6e6a0 の Kantoku/crates に #[test] の関数が 1 つも見つからない（読み取りの誤り）")
if removed_test:
    ng.append("テストのコードで消えた・書き換わった行が %d 行ある（例 %s）" % (len(removed_test), removed_test[0]))
if ignore_added:
    ng.append("差分に #[ignore] を足した行がある（%s）" % ignore_added[0])

for x in removed_test[:20]:
    print("  消えた行: " + x)
if ng:
    print("NG: " + " / ".join(ng))
    sys.exit(1)
print("OK: 2f6e6a0 の #[test] の関数 %d 個の名前が全部残っている。テストのコードで消えた・書き換わった行なし（Q-e で認めた行 %d 行は数えない）。#[ignore] の追加なし" % (total_base_names, len(exempted)))
PY

python3 -I "${d}/check.py" "${base}" "${d}"
code=$?
if [ "${code}" -ne 0 ]; then
  exit 1
fi
exit 0
