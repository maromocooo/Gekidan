#!/usr/bin/env bash
# daihon-check: deps-vuln-bump/s3-c2
# def-hash: sha256:989667ea48ab7989955620ea9c54c1ff5f84b5bea301042826c4da875caa7416
# 上げる前の版で作ったデータベースの見本の写しに向けて、作り直した kantoku の
# daemon start / status --json / stop を順に実行し、写しの user_version と表ごとの行数を確かめる。
set -u

root="$(pwd)"
kantoku="${root}/Kantoku/target/release/kantoku"
sample="${root}/Kantoku/crates/kantoku-core/tests/data/before-rusqlite-upgrade.db"

if ! command -v python3 >/dev/null 2>&1; then
  echo "python3 がないので実行できない"
  exit 77
fi
if [ ! -x "${kantoku}" ]; then
  echo "作り直した kantoku（Kantoku/target/release/kantoku）がない"
  exit 77
fi
if [ ! -f "${sample}" ]; then
  echo "FAIL: 見本 Kantoku/crates/kantoku-core/tests/data/before-rusqlite-upgrade.db がない"
  exit 1
fi

d="$(mktemp -d)"
started=0
cleanup() {
  if [ "${started}" = 1 ]; then
    KANTOKU_DB_PATH="${d}/before-rusqlite-upgrade.db" KANTOKU_STATE_DIR="${d}/state" \
      "${kantoku}" daemon stop </dev/null >/dev/null 2>&1 || true
  fi
  rm -rf "${d}"
}
trap cleanup EXIT

cp "${sample}" "${d}/before-rusqlite-upgrade.db"
export KANTOKU_DB_PATH="${d}/before-rusqlite-upgrade.db"
export KANTOKU_STATE_DIR="${d}/state"

# 表ごとの行数（見本の原本を読み取り専用で数える）
count_rows() {
  python3 -I - "$1" "$2" <<'PY'
import sqlite3, sys
path, mode = sys.argv[1], sys.argv[2]
uri = "file:" + path + ("?mode=ro" if mode == "ro" else "")
c = sqlite3.connect(uri, uri=True)
for (name,) in c.execute("SELECT name FROM sqlite_master WHERE type='table' AND name NOT LIKE 'sqlite_%' ORDER BY name"):
    n = c.execute('SELECT COUNT(*) FROM "%s"' % name.replace('"', '""')).fetchone()[0]
    print("%s\t%d" % (name, n))
c.close()
PY
}

if ! count_rows "${sample}" ro >"${d}/before.txt"; then
  echo "FAIL: 見本の行数を読めない"
  exit 1
fi

fail=0

"${kantoku}" daemon start </dev/null >"${d}/start.out" 2>&1
code="$?"
started=1
if [ "${code}" -ne 0 ]; then
  echo "FAIL: daemon start の終了コードが ${code}"
  cat "${d}/start.out"
  fail=1
fi

"${kantoku}" daemon status --json </dev/null >"${d}/status.json" 2>"${d}/status.err"
code="$?"
if [ "${code}" -ne 0 ]; then
  echo "FAIL: daemon status --json の終了コードが ${code}"
  cat "${d}/status.err"
  fail=1
fi
running="$(python3 -I -c 'import json,sys; print(json.load(open(sys.argv[1])).get("running"))' "${d}/status.json" 2>/dev/null)"
if [ "${running}" != "True" ]; then
  echo "FAIL: status に動いていることが出ていない（running=${running}）"
  cat "${d}/status.json"
  fail=1
fi

"${kantoku}" daemon stop </dev/null >"${d}/stop.out" 2>&1
code="$?"
if [ "${code}" -ne 0 ]; then
  echo "FAIL: daemon stop の終了コードが ${code}"
  cat "${d}/stop.out"
  fail=1
else
  started=0
fi

uv="$(python3 -I -c 'import sqlite3,sys; c=sqlite3.connect(sys.argv[1]); print(c.execute("PRAGMA user_version").fetchone()[0])' "${KANTOKU_DB_PATH}" 2>&1)"
if [ "${uv}" != "2" ]; then
  echo "FAIL: 写しの PRAGMA user_version が 2 ではない（${uv}）"
  fail=1
fi

if ! count_rows "${KANTOKU_DB_PATH}" rw >"${d}/after.txt"; then
  echo "FAIL: 写しの行数を読めない"
  fail=1
else
  while IFS="$(printf '\t')" read -r table n; do
    [ -n "${table}" ] || continue
    m="$(awk -F '\t' -v t="${table}" '$1 == t { print $2 }' "${d}/after.txt")"
    if [ "${m}" != "${n}" ]; then
      echo "FAIL: 表 ${table} の行数が見本と違う（見本 ${n}、写し ${m:-なし}）"
      fail=1
    fi
  done <"${d}/before.txt"
fi

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
echo "OK: start/status/stop が 0、running=true、user_version=2、表ごとの行数が見本と同じ"
exit 0
