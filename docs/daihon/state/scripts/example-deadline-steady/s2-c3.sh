#!/usr/bin/env bash
# daihon-check: example-deadline-steady/s2-c3
# def-hash: sha256:82b8352c19863d9bdea9f9b6388f32c8a7df57bf736310638cefb9115e0b81b6
# 比べる元の commit にあった #[test] の関数が今も全部あり、前からあるテストの変更が
# 日付の値だけ（assert の行を消す・期待を緩める変更が無い）ことを確かめる。
# Kantoku の script-start-busy-retry の直しの分は、その commit を比べる元にして除く。
set -u

if ! command -v python3 >/dev/null 2>&1; then
  echo "python3 が無いので確かめられない" >&2
  exit 77
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

cat > "${d}/check.py" <<'PY'
import collections, os, re, subprocess, sys

REPOS = [
    ("Daihon", "bed8a4a", ["crates"], None),
    ("Kantoku", "72cceec", ["crates"], "script-start-busy-retry"),
    ("Sakka", "6cd81b0", ["src", "tests"], None),
]
ng = []

def git(repo, *args, check=True):
    p = subprocess.run(["git", "-C", repo] + list(args), stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    if check and p.returncode != 0:
        raise RuntimeError("git %s: %s" % (" ".join(args), p.stderr.decode("utf-8", "replace").strip()))
    return p.stdout.decode("utf-8", "replace")

FN = re.compile(r'^\s*(?:pub(?:\([^)]*\))?\s+)?(?:async\s+)?(?:unsafe\s+)?fn\s+([A-Za-z_][A-Za-z0-9_]*)')
TEST = re.compile(r'^\s*#\[test\]\s*$')

def test_names(text):
    names, pending = [], False
    for line in text.splitlines():
        if TEST.match(line):
            pending = True
            continue
        if pending:
            m = FN.match(line)
            if m:
                names.append(m.group(1))
                pending = False
            elif line.strip() == "" or line.strip().startswith(("#[", "//")):
                continue
            else:
                pending = False
    return names

def norm(line):
    s = re.sub(r'from_ymd_opt\(\s*\d+\s*,\s*\d+\s*,\s*\d+\s*\)', 'from_ymd_opt(DATE)', line)
    s = re.sub(r'\d{4}-\d{2}-\d{2}', 'DATE', s)
    return s.strip()

def test_region_start(path, text):
    # tests/ の下のファイルは全部、src のファイルは #[cfg(test)] から後ろをテストの所とみる
    if path.startswith("tests/") or "/tests/" in path:
        return 1
    for i, line in enumerate(text.splitlines(), 1):
        if line.strip().startswith("#[cfg(test)]"):
            return i
    return None

HUNK = re.compile(r'^@@ -(\d+)(?:,(\d+))? \+(\d+)(?:,(\d+))? @@')

def parse_diff(repo, base, paths):
    out = git(repo, "diff", "-U0", "--no-renames", "--no-color", "--no-ext-diff", base, "--", *paths)
    files = collections.OrderedDict()
    cur = None
    for line in out.splitlines():
        if line.startswith("diff --git "):
            m = re.match(r'^diff --git a/(.*) b/(.*)$', line)
            cur = m.group(1) if m else None
            files.setdefault(cur, [])
            continue
        m = HUNK.match(line)
        if m and cur is not None:
            files[cur].append({"old": int(m.group(1)), "rem": [], "add": []})
            continue
        if not files.get(cur):
            continue
        if line.startswith("-"):
            files[cur][-1]["rem"].append(line[1:])
        elif line.startswith("+"):
            files[cur][-1]["add"].append(line[1:])
    return files

total_base_tests = 0
for repo, base, paths, exclude in REPOS:
    try:
        git(repo, "rev-parse", "--verify", "-q", base + "^{commit}")
    except Exception:
        ng.append("NG: %s に比べる元の commit %s が無い" % (repo, base))
        continue
    # 除く直しの commit（Kantoku の script-start-busy-retry）が触ったファイルは、その直しの後を比べる元にする
    ex_files, ex_ref = set(), None
    if exclude:
        ex_ref = git(repo, "log", "-1", "--format=%H", "--grep=" + exclude, base + "..HEAD").strip() or None
        if ex_ref:
            for f in git(repo, "log", "--format=", "--name-only", "--grep=" + exclude, base + "..HEAD", "--", *paths).splitlines():
                if f.strip():
                    ex_files.add(f.strip())

    def base_ref_for(f):
        return ex_ref if f in ex_files else base

    # 1) 比べる元にあったテストの名前
    base_files = [f for f in git(repo, "ls-tree", "-r", "--name-only", base, "--", *paths).splitlines() if f.endswith(".rs")]
    base_files_ex = []
    if ex_ref:
        base_files_ex = [f for f in git(repo, "ls-tree", "-r", "--name-only", ex_ref, "--", *sorted(ex_files)).splitlines() if f.endswith(".rs")]
    base_tests = []
    for f in sorted(set([x for x in base_files if x not in ex_files] + base_files_ex)):
        text = git(repo, "show", "%s:%s" % (base_ref_for(f), f), check=False)
        for n in test_names(text):
            base_tests.append((f, n))
    total_base_tests += len(base_tests)
    if not base_tests:
        ng.append("NG: %s の比べる元 %s から #[test] の関数の名前が 1 つも取れない" % (repo, base))
        continue

    # 今のテストの名前（作業中のフォルダ。まだ commit していない新しいファイルも含む）
    cur_files = [f for f in git(repo, "ls-files", "-co", "--exclude-standard", "--", *paths).splitlines() if f.endswith(".rs")]
    cur_by_file, cur_all = {}, set()
    for f in cur_files:
        p = os.path.join(repo, f)
        if not os.path.isfile(p):
            continue
        with open(p, encoding="utf-8", errors="replace") as fh:
            names = set(test_names(fh.read()))
        cur_by_file[f] = names
        cur_all |= names
    for f, n in base_tests:
        if n in cur_by_file.get(f, set()) or n in cur_all:
            continue
        ng.append("NG: %s の比べる元にあったテスト %s（%s）が今は無い" % (repo, n, f))

    # 2) 前からあるテストの所で消えた・変わった行が、日付の値を変えただけか
    diffs = []
    other = parse_diff(repo, base, paths)
    for f, hs in other.items():
        if f not in ex_files:
            diffs.append((f, base, hs))
    if ex_ref and ex_files:
        for f, hs in parse_diff(repo, ex_ref, sorted(ex_files)).items():
            diffs.append((f, ex_ref, hs))
    for f, ref, hs in diffs:
        btext = git(repo, "show", "%s:%s" % (ref, f), check=False)
        start = test_region_start(f, btext)
        if start is None:
            continue
        for h in hs:
            rem = [(h["old"] + i, l) for i, l in enumerate(h["rem"])]
            rem = [(no, l) for no, l in rem if no >= start]
            if not rem:
                continue
            added = collections.Counter(norm(l) for l in h["add"])
            for no, l in rem:
                k = norm(l)
                if k == "":
                    continue
                if added[k] > 0:
                    added[k] -= 1
                    continue
                kind = "assert の行が消えたか変わった" if "assert" in l else "日付の値のほかに変わった行がある"
                ng.append("NG: %s の %s %d 行目: %s: %s" % (repo, f, no, kind, l.strip()[:160]))

for line in ng:
    print(line)
if ng:
    sys.exit(1)
print("比べる元にあったテスト %d 個が今も全部あり、前からあるテストの変更は日付の値だけ" % total_base_tests)
PY

python3 -I "${d}/check.py"
code=$?
if [ "${code}" -ne 0 ] && [ "${code}" -ne 1 ]; then
  echo "NG: 確かめのスクリプトが途中で止まった（終了コード ${code}）"
fi
if [ "${code}" -ne 0 ]; then
  exit 1
fi
exit 0
