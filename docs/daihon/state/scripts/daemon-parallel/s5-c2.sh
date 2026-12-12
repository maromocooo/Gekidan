#!/usr/bin/env bash
# daihon-check: daemon-parallel/s5-c2
# def-hash: sha256:81e0c8fb7a66ac2bc9e89b2ab53945bab44a573ba042055b9ae46f7199be4474
# Kantoku の 2f6e6a0 からの crates の差分で、テストのコードの行が消えていない・書き換わっていない、
# 2f6e6a0 の #[test] の関数の名前が全部残っている、#[ignore] を足した行が無い、を確かめる。
# オーナーが kantoku-prompt-not-arg の Q-e で認めた、偽のエージェントが頼みを読む 8 行の書き換えは数えない。
set -u

base="2f6e6a0"

if ! command -v python3 >/dev/null 2>&1; then
  echo "python3 が無いので確かめられない" >&2
  exit 77
fi
if ! git -C Kantoku rev-parse --verify -q "${base}^{commit}" >/dev/null 2>&1; then
  echo "NG: Kantoku に ${base} の commit が無い"
  exit 1
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

cat > "${d}/check.py" <<'PY'
import re, subprocess, sys
from collections import Counter

BASE = sys.argv[1]
REPO = "Kantoku"

def git(*args):
    return subprocess.run(["git", "-C", REPO] + list(args), check=True,
                          stdout=subprocess.PIPE).stdout.decode("utf-8", "replace")

def strip_code(src):
    """文字列・文字・コメントを空白に置き換える（改行は残す）。"""
    out = list(src)
    n = len(src)
    i = 0
    def blank(a, b):
        for k in range(a, min(b, n)):
            if out[k] != "\n":
                out[k] = " "
    def is_ident(c):
        return c.isalnum() or c == "_"
    while i < n:
        c = src[i]
        if c == "/" and i + 1 < n and src[i + 1] == "/":
            j = src.find("\n", i)
            j = n if j < 0 else j
            blank(i, j); i = j; continue
        if c == "/" and i + 1 < n and src[i + 1] == "*":
            depth = 1; j = i + 2
            while j < n and depth > 0:
                if src.startswith("/*", j): depth += 1; j += 2
                elif src.startswith("*/", j): depth -= 1; j += 2
                else: j += 1
            blank(i, j); i = j; continue
        m = re.match(r'(?:b|c)?r(#*)"', src[i:i + 300]) if c in "bcr" and (i == 0 or not is_ident(src[i - 1])) else None
        if m:
            end = '"' + m.group(1)
            j = src.find(end, i + m.end())
            j = n if j < 0 else j + len(end)
            blank(i, j); i = j; continue
        if c == '"' or (c in "bc" and i + 1 < n and src[i + 1] == '"' and (i == 0 or not is_ident(src[i - 1]))):
            j = i + (1 if c == '"' else 2)
            while j < n and src[j] != '"':
                j += 2 if src[j] == "\\" else 1
            j = min(n, j + 1)
            blank(i, j); i = j; continue
        if c == "'" or (c == "b" and i + 1 < n and src[i + 1] == "'" and (i == 0 or not is_ident(src[i - 1]))):
            s = i + (1 if c == "'" else 2)
            if s < n and src[s] == "\\":
                j = s + 1
                while j < n and src[j] != "'":
                    j += 1
                j = min(n, j + 1)
                blank(i, j); i = j; continue
            if s + 1 < n and src[s + 1] == "'" and src[s] != "\n":
                blank(i, s + 2); i = s + 2; continue
            i += 1; continue
        i += 1
    return "".join(out)

def match_close(code, open_idx, o, cl):
    depth = 0
    for k in range(open_idx, len(code)):
        ch = code[k]
        if ch == o: depth += 1
        elif ch == cl:
            depth -= 1
            if depth == 0:
                return k
    return len(code) - 1

ATTR = re.compile(r"#\s*\[")
ITEM = re.compile(r"\s*(?:pub\s*(?:\([^)]*\))?\s*)?(?:(?:const|async|unsafe|extern\s*(?:\"[^\"]*\")?)\s+)*(fn|mod)\s+([A-Za-z_][A-Za-z0-9_]*)")

def analyse(src):
    """テストの行（1 始まりの行番号の集合）と、#[test] の関数の名前の数え上げと、#[ignore] の付いた行を返す。"""
    code = strip_code(src)
    line_of = []
    ln = 1
    for ch in code:
        line_of.append(ln)
        if ch == "\n": ln += 1
    def L(idx):
        return line_of[idx] if idx < len(line_of) else ln
    test_lines = set()
    names = Counter()
    ignore_lines = set()
    pos = 0
    while True:
        m = ATTR.search(code, pos)
        if not m:
            break
        start = m.start()
        # 続く属性をまとめて読む
        attrs = []
        k = start
        while True:
            m2 = re.compile(r"\s*#\s*\[").match(code, k)
            if not m2:
                break
            ob = m2.end() - 1
            cb = match_close(code, ob, "[", "]")
            body = re.sub(r"\s+", "", code[ob + 1:cb])
            attrs.append((body, L(ob)))
            k = cb + 1
        for body, l in attrs:
            if re.match(r"ignore\b", body):
                ignore_lines.add(l)
        is_test = any(b == "test" for b, _ in attrs)
        is_cfg_test = any(b == "cfg(test)" for b, _ in attrs)
        im = ITEM.match(code, k)
        if im and ((im.group(1) == "fn" and is_test) or (im.group(1) == "mod" and is_cfg_test)):
            if im.group(1) == "fn":
                names[im.group(2)] += 1
            # 本体の { を探す（; が先なら本体なし）
            j = im.end()
            depth_p = 0
            end_idx = None
            while j < len(code):
                ch = code[j]
                if ch in "(<[": depth_p += 1
                elif ch in ")>]": depth_p = max(0, depth_p - 1)
                elif ch == "{" and depth_p == 0:
                    end_idx = match_close(code, j, "{", "}"); break
                elif ch == ";" and depth_p == 0:
                    end_idx = j; break
                j += 1
            if end_idx is None:
                end_idx = len(code) - 1
            for x in range(L(start), L(end_idx) + 1):
                test_lines.add(x)
        pos = k if k > start else m.end()
    return test_lines, names, ignore_lines

def is_tests_dir(path):
    return "/tests/" in "/" + path

problems = []

# 1. テストの名前
old_files = [p for p in git("ls-tree", "-r", "--name-only", BASE, "--", "crates").splitlines() if p.endswith(".rs")]
old_info = {}
for p in old_files:
    src = git("show", "%s:%s" % (BASE, p))
    old_info[p] = analyse(src)
new_info = {}
def new_analysis(p):
    if p not in new_info:
        try:
            with open("%s/%s" % (REPO, p), encoding="utf-8", errors="replace") as f:
                new_info[p] = analyse(f.read())
        except FileNotFoundError:
            new_info[p] = (set(), Counter(), set())
    return new_info[p]

total_old = 0
for p in old_files:
    on = old_info[p][1]
    total_old += sum(on.values())
    if not on:
        continue
    nn = new_analysis(p)[1]
    for name, cnt in sorted(on.items()):
        if nn.get(name, 0) < cnt:
            problems.append("2f6e6a0 の %s にあったテスト %s が今は無い" % (p, name))

# 2. 差分のテストの行
diff = git("diff", "--no-renames", "--no-color", "--no-ext-diff", "-U0", BASE, "--", "crates")
cur_old = cur_new = None
oldln = newln = 0
removed = []
added = []
for line in diff.splitlines():
    if line.startswith("diff --git "):
        cur_old = cur_new = None; continue
    if line.startswith("--- "):
        cur_old = None if line[4:] == "/dev/null" else line[4:][2:]; continue
    if line.startswith("+++ "):
        cur_new = None if line[4:] == "/dev/null" else line[4:][2:]; continue
    m = re.match(r"@@ -(\d+)(?:,\d+)? \+(\d+)(?:,\d+)? @@", line)
    if m:
        oldln = int(m.group(1)); newln = int(m.group(2))
        continue
    if line.startswith("-"):
        if cur_old and cur_old.endswith(".rs"):
            removed.append((cur_old, oldln, line[1:]))
        oldln += 1
    elif line.startswith("+"):
        if cur_new and cur_new.endswith(".rs"):
            added.append((cur_new, newln, line[1:]))
        newln += 1

# オーナーが kantoku-prompt-not-arg の Q-e で名指しで認めた 8 行（そのファイルで 1 回ずつだけ数えない）
FMT_LINES = ['for a in "$@"; do last="$a"; done', 'prompt="${{last#--print=}}"']
EXEMPT = {
    "crates/kantoku-core/tests/common/e2e.rs": FMT_LINES,
    "crates/kantoku-core/tests/parallel_parts.rs": FMT_LINES,
    "crates/kantoku-core/tests/clarify_and_notify.rs": FMT_LINES,
    "crates/kantoku-core/tests/phase1_capabilities.rs": [
        'let worker_script = r##"for a in "$@"; do last="$a"; done',
        'prompt="${last#--print=}"',
    ],
}
left = {(f, t): 1 for f, ts in EXEMPT.items() for t in ts}
exempted = 0
bad_removed = []
for p, l, text in removed:
    if is_tests_dir(p) or (p in old_info and l in old_info[p][0]):
        key = (p, text.strip())
        if left.get(key, 0) > 0:
            left[key] -= 1
            exempted += 1
            continue
        bad_removed.append((p, l, text))
for p, l, text in bad_removed[:5]:
    problems.append("テストのコードの行が消えた・書き換わった: %s:%d: %s" % (p, l, text.strip()))
if len(bad_removed) > 5:
    problems.append("ほかにもテストのコードの行が %d 行消えた・書き換わった" % (len(bad_removed) - 5))

for p, l, text in added:
    if l in new_analysis(p)[2]:
        problems.append("差分に #[ignore] を足した行がある: %s:%d: %s" % (p, l, text.strip()))

print("INFO: 2f6e6a0 の .rs %d ファイル、#[test] の関数 %d 個、差分の消えた行 %d・足した行 %d（.rs）、認められた書き換えとして数えなかった行 %d"
      % (len(old_files), total_old, len(removed), len(added), exempted))
if total_old == 0:
    problems.append("2f6e6a0 の Kantoku/crates に #[test] の関数が 1 つも見つからない（読み取りの誤り）")
for pr in problems:
    print("NG: " + pr)
sys.exit(1 if problems else 0)
PY

python3 -I "${d}/check.py" "${base}"
code=$?
if [ "${code}" -ne 0 ]; then
  echo "NG: テストのコードの確かめが通らなかった（終了コード ${code}）"
  exit 1
fi
echo "OK: 2f6e6a0 のテストの名前は全部残り、テストのコードの行の削除・書き換えと #[ignore] の追加は無い"
exit 0
