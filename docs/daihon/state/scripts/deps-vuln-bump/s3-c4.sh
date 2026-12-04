#!/usr/bin/env bash
# daihon-check: deps-vuln-bump/s3-c4
# def-hash: sha256:ed6b7a50ed14e95ab421f48bbd5fe5e492e024b2e863c74e419229cb59e7adaf
# 見本のデータベースの写しを読み取り専用で開き、sqlite_master の sql の文と
# 全部の表の全部の行の文字列の値に /Users/・/home/・@ が出てこないことを確かめる。
set -u

src="Kantoku/crates/kantoku-core/tests/data/before-rusqlite-upgrade.db"

if ! command -v python3 >/dev/null 2>&1; then
  echo "SKIP: python3 がない"
  exit 77
fi
if ! python3 -I -c 'import sqlite3' >/dev/null 2>&1; then
  echo "SKIP: python3 に sqlite3 モジュールがない"
  exit 77
fi

if [ ! -f "${src}" ]; then
  echo "FAIL: 見本 ${src} がない"
  exit 1
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

cp "${src}" "${d}/before-rusqlite-upgrade.db" || { echo "FAIL: 写せない"; exit 1; }

python3 -I - "${d}/before-rusqlite-upgrade.db" <<'PY'
import sqlite3, sys, urllib.parse

path = sys.argv[1]
uri = "file:" + urllib.parse.quote(path) + "?mode=ro"
try:
    con = sqlite3.connect(uri, uri=True)
    cur = con.cursor()
    rows = cur.execute("SELECT type, name, sql FROM sqlite_master").fetchall()
except Exception as e:
    print("FAIL: 読み取り専用で開けない: %s" % e)
    sys.exit(1)

needles = ["/Users/", "/home/", "@"]
hits = []
nstmt = 0
nval = 0

for typ, name, sql in rows:
    if isinstance(sql, str):
        nstmt += 1
        for n in needles:
            if n in sql:
                hits.append("sqlite_master(%s %s) の sql に %r" % (typ, name, n))

tables = [name for typ, name, _ in rows if typ == "table"]
for t in tables:
    q = 'SELECT * FROM "%s"' % t.replace('"', '""')
    try:
        for i, row in enumerate(cur.execute(q).fetchall()):
            for j, v in enumerate(row):
                if isinstance(v, str):
                    nval += 1
                    for n in needles:
                        if n in v:
                            hits.append("表 %s の %d 行目 %d 列目に %r" % (t, i + 1, j + 1, n))
    except Exception as e:
        print("FAIL: 表 %s を読めない: %s" % (t, e))
        sys.exit(1)

con.close()
print("表 %d 個、sql の文 %d 個、文字列の値 %d 個を読んだ" % (len(tables), nstmt, nval))
if hits:
    for h in hits[:50]:
        print("FAIL: " + h)
    print("FAIL: 見つかった数 %d" % len(hits))
    sys.exit(1)
print("OK: /Users/・/home/・@ はどこにも出てこない")
PY
rc=$?
exit "${rc}"
