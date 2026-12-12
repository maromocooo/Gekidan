#!/usr/bin/env bash
# daihon-check: kantoku-prompt-not-arg/s2-c3
# def-hash: sha256:6024e9587bca173064cce117661b6e48c8ec8332a8d36c4bca278aa1533996c8
# 30e1050 からのテストのコードの差分が、r7 で認めた 8 行の書き換えだけであること、
# 30e1050 のテストの名前が今も全部あること、#[ignore] が before_rusqlite_upgrade.rs の 1 行だけであること、
# 偽のエージェントを使う結合のテスト 5 つが通ることを確かめる。
set -u

base="30e1050"

if ! command -v git >/dev/null 2>&1; then
  echo "git が無いので確かめられない" >&2
  exit 77
fi
if ! command -v python3 >/dev/null 2>&1; then
  echo "python3 が無いので確かめられない" >&2
  exit 77
fi
if [ -d "${HOME}/.cargo/bin" ]; then
  PATH="${HOME}/.cargo/bin:${PATH}"
  export PATH
fi
if ! command -v cargo >/dev/null 2>&1; then
  echo "cargo が無いので確かめられない" >&2
  exit 77
fi
if ! git -C Kantoku cat-file -e "${base}^{commit}" 2>/dev/null; then
  echo "Kantoku に ${base} の commit が無いので確かめられない" >&2
  exit 77
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

ng=0

# ---- 1. 差分のテストのコードの行と、テストの名前 ----
if ! git -C Kantoku diff --no-renames -U0 "${base}" -- crates > "${d}/diff" 2>"${d}/diff.err"; then
  echo "NG: git diff ${base} -- crates が失敗した: $(head -n 1 "${d}/diff.err")"
  exit 1
fi

cat > "${d}/scan.py" <<'PY'
import os
import re
import subprocess
import sys

base = sys.argv[1]
diff_path = sys.argv[2]
KROOT = "Kantoku"


def is_ident_start(c):
    return c.isalpha() or c == "_"


def is_ident_char(c):
    return c.isalnum() or c == "_"


def scan(src):
    """Rust のソースから、テストのコードの行の番号の集まりと、#[test] の関数の名前を返す。"""
    n = len(src)
    i = 0
    line = 1
    depth = 0
    test_lines = set()
    names = []
    pend_cfg = None  # #[cfg(test)] の行
    pend_test = None  # #[test] の行
    await_open = None  # 領域の始まりの行（次の { を待つ）
    await_name = False
    regions = []  # (始まりの行, { を開く前の深さ)

    def skip_str(j, hashes):
        # j は開きの " の位置。閉じの位置の次を返す
        nonlocal line
        j += 1
        while j < n:
            c = src[j]
            if c == "\n":
                line += 1
            if hashes is None and c == "\\":
                if j + 1 < n and src[j + 1] == "\n":
                    line += 1
                j += 2
                continue
            if c == '"':
                h = hashes or 0
                if src[j + 1:j + 1 + h] == "#" * h:
                    return j + 1 + h
            j += 1
        return j

    while i < n:
        c = src[i]
        if c == "\n":
            line += 1
            i += 1
            continue
        if c.isspace():
            i += 1
            continue
        if src.startswith("//", i):
            while i < n and src[i] != "\n":
                i += 1
            continue
        if src.startswith("/*", i):
            lvl = 0
            while i < n:
                if src.startswith("/*", i):
                    lvl += 1
                    i += 2
                    continue
                if src.startswith("*/", i):
                    lvl -= 1
                    i += 2
                    if lvl == 0:
                        break
                    continue
                if src[i] == "\n":
                    line += 1
                i += 1
            continue
        if c == '"':
            i = skip_str(i, None)
            continue
        if c == "'":
            if i + 1 < n and src[i + 1] == "\\":
                j = i + 2
                while j < n and src[j] != "'" and src[j] != "\n":
                    j += 1
                i = j + 1
                continue
            if i + 2 < n and src[i + 2] == "'":
                i += 3
                continue
            i += 1  # ライフタイム
            continue
        if c == "#" and i + 1 < n and src[i + 1] in "[!":
            start_line = line
            j = i + 1
            if src[j] == "!":
                j += 1
            if j < n and src[j] == "[":
                k = j
                bd = 0
                buf = []
                while k < n:
                    ch = src[k]
                    if ch == "\n":
                        line += 1
                    if ch == '"':
                        k = skip_str(k, None)
                        buf.append('""')
                        continue
                    if ch == "[":
                        bd += 1
                    elif ch == "]":
                        bd -= 1
                        if bd == 0:
                            k += 1
                            break
                    buf.append(ch)
                    k += 1
                attr = re.sub(r"\s+", "", "".join(buf))
                if src[i + 1] != "!":
                    if attr == "[cfg(test)":
                        pend_cfg = start_line if pend_cfg is None else pend_cfg
                    elif attr == "[test":
                        pend_test = start_line if pend_test is None else pend_test
                i = k
                continue
            i += 1
            continue
        if is_ident_start(c):
            j = i
            while j < n and is_ident_char(src[j]):
                j += 1
            word = src[i:j]
            # 文字列の前置き（r"", r#""#, b"", br"", c"", cr""）と、b'x'
            if word in ("r", "br", "cr") and j < n and src[j] in '"#':
                k = j
                while k < n and src[k] == "#":
                    k += 1
                if k < n and src[k] == '"':
                    i = skip_str(k, k - j)
                    continue
            if word in ("b", "c") and j < n and src[j] == '"':
                i = skip_str(j, None)
                continue
            if word == "b" and j < n and src[j] == "'":
                i = j
                continue
            if await_name:
                names.append(word)
                await_name = False
            elif word == "mod":
                if pend_cfg is not None:
                    await_open = pend_cfg
                pend_cfg = None
                pend_test = None
            elif word == "fn":
                if pend_test is not None:
                    await_open = pend_test if pend_cfg is None else min(pend_cfg, pend_test)
                    await_name = True
                pend_cfg = None
                pend_test = None
            i = j
            continue
        if c == "{":
            if await_open is not None:
                regions.append((await_open, depth))
                await_open = None
            pend_cfg = None
            pend_test = None
            depth += 1
            i += 1
            continue
        if c == "}":
            depth -= 1
            while regions and regions[-1][1] >= depth:
                s, _ = regions.pop()
                test_lines.update(range(s, line + 1))
            pend_cfg = None
            pend_test = None
            i += 1
            continue
        if c == ";":
            if await_open is not None:
                test_lines.update(range(await_open, line + 1))
                await_open = None
            pend_cfg = None
            pend_test = None
            i += 1
            continue
        i += 1
    return test_lines, names


def under_tests(path):
    return path.endswith(".rs") and "tests" in path.split("/")[:-1]


def read_old(path):
    r = subprocess.run(["git", "-C", KROOT, "show", base + ":" + path],
                       stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
    if r.returncode != 0:
        return None
    return r.stdout.decode("utf-8", "replace")


def read_new(path):
    p = os.path.join(KROOT, path)
    if not os.path.isfile(p):
        return None
    with open(p, encoding="utf-8", errors="replace") as f:
        return f.read()


cache = {}


def test_set(path, which):
    key = (path, which)
    if key not in cache:
        if not path.endswith(".rs"):
            cache[key] = ("none", set())
        elif under_tests(path):
            cache[key] = ("all", set())
        else:
            src = read_old(path) if which == "old" else read_new(path)
            cache[key] = ("set", scan(src)[0] if src is not None else set())
    return cache[key]


def is_test_line(path, which, ln):
    kind, s = test_set(path, which)
    if kind == "all":
        return True
    if kind == "none":
        return False
    return ln in s


T = "crates/kantoku-core/tests/"
A1 = 'for a in "$@"; do last="$a"; done'
A2 = 'prompt="${{last#--print=}}"'
allowed = {
    T + "common/e2e.rs": {A1, A2},
    T + "parallel_parts.rs": {A1, A2},
    T + "clarify_and_notify.rs": {A1, A2},
    T + "phase1_capabilities.rs": {
        'let worker_script = r##"for a in "$@"; do last="$a"; done',
        'prompt="${last#--print=}"',
    },
}

ng = []

# 差分を読む
removed = []  # (ファイル, 古い行番号, 行, かたまりの番号)
added = []  # (ファイル, 新しい行番号, 行, かたまりの番号)
with open(diff_path, encoding="utf-8", errors="replace") as f:
    dlines = f.read().split("\n")
old_path = new_path = None
hunk = -1
oln = nln = 0
in_hunk = False
for dl in dlines:
    if dl.startswith("diff --git "):
        in_hunk = False
        old_path = new_path = None
        continue
    if not in_hunk and dl.startswith("--- "):
        p = dl[4:]
        old_path = None if p == "/dev/null" else p[2:]
        continue
    if not in_hunk and dl.startswith("+++ "):
        p = dl[4:]
        new_path = None if p == "/dev/null" else p[2:]
        continue
    m = re.match(r"^@@ -(\d+)(?:,(\d+))? \+(\d+)(?:,(\d+))? @@", dl)
    if m:
        in_hunk = True
        hunk += 1
        oln = int(m.group(1))
        nln = int(m.group(3))
        continue
    if not in_hunk:
        continue
    if dl.startswith("-"):
        removed.append((old_path, oln, dl[1:], hunk))
        oln += 1
    elif dl.startswith("+"):
        added.append((new_path, nln, dl[1:], hunk))
        nln += 1
    elif dl.startswith(" "):
        oln += 1
        nln += 1

# 消えた行のうち、テストのコードの行（30e1050 のファイルで決める）
seen = {}
ok_hunks = set()
for path, ln, text, h in removed:
    if path is None or not is_test_line(path, "old", ln):
        continue
    t = text.strip()
    if path in allowed and t in allowed[path]:
        seen[(path, t)] = seen.get((path, t), 0) + 1
        ok_hunks.add(h)
        if seen[(path, t)] > 1:
            ng.append("NG: %s で r7 の行が 2 回以上消えた: %s" % (path, t))
    else:
        ng.append("NG: r7 で認めた 8 行のほかに、テストのコードの行が消えたか書き換わった: %s の %s の %d 行目: %s"
                  % (path, base, ln, t))

# 4 つのファイルで足した行
count4 = 0
for path, ln, text, h in added:
    if path not in allowed:
        continue
    count4 += 1
    if h not in ok_hunks:
        ng.append("NG: %s の %d 行目に、r7 の行が消えたかたまりの外で行が足された: %s" % (path, ln, text.strip()))
    if "assert" in text or "#[" in text:
        ng.append("NG: %s の %d 行目に足した行に assert か #[ がある: %s" % (path, ln, text.strip()))
if count4 > 8:
    ng.append("NG: 4 つのファイルで足した行が %d 行で、8 行を超える" % count4)

# テストの名前
r = subprocess.run(["git", "-C", KROOT, "ls-tree", "-r", "--name-only", base, "--", "crates"],
                   stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
old_names = set()
for p in r.stdout.decode("utf-8", "replace").split("\n"):
    if p.endswith(".rs"):
        src = read_old(p)
        if src is not None:
            old_names.update(scan(src)[1])
new_names = set()
for root, dirs, files in os.walk(os.path.join(KROOT, "crates")):
    dirs[:] = [x for x in dirs if x not in ("target", "node_modules", ".git")]
    for fn in files:
        if fn.endswith(".rs"):
            with open(os.path.join(root, fn), encoding="utf-8", errors="replace") as f:
                new_names.update(scan(f.read())[1])
if not old_names:
    ng.append("NG: %s の Kantoku/crates から #[test] の関数の名前を取り出せない" % base)
missing = sorted(old_names - new_names)
if missing:
    ng.append("NG: %s にあったテストが今は無い: %s" % (base, " ".join(missing[:10])))

for x in ng:
    print(x)
print("info: テストのコードで消えた行 %d、4 つのファイルで足した行 %d、%s のテストの名前 %d 個"
      % (sum(seen.values()), count4, base, len(old_names)), file=sys.stderr)
sys.exit(1 if ng else 0)
PY

if ! PYTHONIOENCODING=utf-8 python3 "${d}/scan.py" "${base}" "${d}/diff"; then
  ng=1
fi

# ---- 2. #[ignore] ----
grep -rn '#\[ignore' Kantoku/crates > "${d}/ignore" 2>/dev/null
n_ignore="$(wc -l < "${d}/ignore" | tr -d ' ')"
if [ "${n_ignore}" != "1" ] || ! grep -q 'before_rusqlite_upgrade\.rs:' "${d}/ignore"; then
  other="$(grep -v 'before_rusqlite_upgrade\.rs:' "${d}/ignore" | head -n 1)"
  echo "NG: #[ignore] の行が before_rusqlite_upgrade.rs の 1 行だけでない（${n_ignore} 行。${other}）"
  ng=1
fi

# ---- 3. cargo test ----
(cd Kantoku && cargo test --locked -p kantoku-core --test overseer_e2e --test parallel_parts \
  --test clarify_and_notify --test phase1_capabilities --test cross_project_qa_e2e) > "${d}/cargo.log" 2>&1
code=$?
if [ "${code}" -ne 0 ]; then
  echo "NG: cargo test が終了コード ${code} で終わった: $(grep -E 'FAILED|panicked|^error' "${d}/cargo.log" | head -n 1)"
  ng=1
fi
n_ok="$(grep -c 'test result: ok' "${d}/cargo.log")"
if [ "${n_ok}" != "5" ]; then
  echo "NG: cargo test の test result: ok の行が ${n_ok} 個で、5 つでない"
  ng=1
fi
bad="$(grep 'test result:' "${d}/cargo.log" | grep -v ' 0 failed' | head -n 1)"
if [ -n "${bad}" ]; then
  echo "NG: cargo test の failed が 0 でない行がある: ${bad}"
  ng=1
fi

if [ "${ng}" -ne 0 ]; then
  exit 1
fi
echo "ok: テストのコードの差分は r7 の 8 行の書き換えだけ、${base} のテストの名前は全部あり、#[ignore] は 1 行だけ、cargo test は 5 つとも ok"
exit 0
