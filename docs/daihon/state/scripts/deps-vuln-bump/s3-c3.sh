#!/usr/bin/env bash
# daihon-check: deps-vuln-bump/s3-c3
# def-hash: sha256:b95058683f1fc6569ea81d59f42e55d32ce66d49e58b00f91d2f1a8d96d15b09
# 上げる前の版のデータベースの見本の写しと状態フォルダに向けたまま、写した Daihon/examples/v2 を
# daemon に定期の見張り（1m・モデルなし）として登録し、status --json で間隔を見て、
# watch --stop と daemon stop で片づけたあと、写しの表ごとの行数が見本と同じかを確かめる。
set -u

root="$(pwd)"
kantoku="${root}/Kantoku/target/release/kantoku"
sample="${root}/Kantoku/crates/kantoku-core/tests/data/before-rusqlite-upgrade.db"
examples="${root}/Daihon/examples/v2"

if ! command -v python3 >/dev/null 2>&1; then
  echo "python3 がないので実行できない"
  exit 77
fi
if ! command -v git >/dev/null 2>&1; then
  echo "git がないので実行できない"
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
if [ ! -d "${examples}" ]; then
  echo "FAIL: Daihon/examples/v2 がない"
  exit 1
fi

d="$(mktemp -d)"
d="$(cd "${d}" && pwd -P)"
started=0
watching=0
cleanup() {
  if [ "${watching}" = 1 ]; then
    "${kantoku}" watch --root "${d}/sample" --stop </dev/null >/dev/null 2>&1 || true
  fi
  if [ "${started}" = 1 ]; then
    "${kantoku}" daemon stop </dev/null >/dev/null 2>&1 || true
  fi
  rm -rf "${d}"
}
trap cleanup EXIT

cp "${sample}" "${d}/before-rusqlite-upgrade.db"
export KANTOKU_DB_PATH="${d}/before-rusqlite-upgrade.db"
export KANTOKU_STATE_DIR="${d}/state"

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

# 見本の台本を写して git init と最初の commit
cp -R "${examples}" "${d}/sample"
if ! (cd "${d}/sample" && git init -q && git add -A \
      && git -c user.name=kantoku-verify -c user.email=verify@example.invalid \
             -c commit.gpgsign=false commit -q -m init) >"${d}/git.out" 2>&1; then
  echo "FAIL: 写した見本で git init と最初の commit ができない"
  cat "${d}/git.out"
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

"${kantoku}" watch --root "${d}/sample" --interval 1m --no-model </dev/null >"${d}/watch.out" 2>&1
code="$?"
watching=1
if [ "${code}" -ne 0 ]; then
  echo "FAIL: watch --interval 1m の終了コードが ${code}"
  cat "${d}/watch.out"
  fail=1
fi
if ! grep -q '1m' "${d}/watch.out"; then
  echo "FAIL: watch の出力に間隔 1m が出ていない"
  cat "${d}/watch.out"
  fail=1
fi

"${kantoku}" status --root "${d}/sample" --json </dev/null >"${d}/status.json" 2>"${d}/status.err"
code="$?"
if [ "${code}" -ne 0 ]; then
  echo "FAIL: status --json の終了コードが ${code}"
  cat "${d}/status.err"
  fail=1
fi
periodic="$(python3 -I - "${d}/status.json" <<'PY' 2>&1
import json, sys
s = json.load(open(sys.argv[1]))
p = s.get("periodic") or {}
ws = p.get("watches") or []
ok = p.get("registered") is True and any(w.get("interval") == "1m" for w in ws)
print("ok" if ok else "registered=%r intervals=%r" % (p.get("registered"), [w.get("interval") for w in ws]))
PY
)"
if [ "${periodic}" != "ok" ]; then
  echo "FAIL: status に定期の見張りの登録と間隔 1m が出ていない（${periodic}）"
  cat "${d}/status.json"
  fail=1
fi

"${kantoku}" watch --root "${d}/sample" --stop </dev/null >"${d}/wstop.out" 2>&1
code="$?"
if [ "${code}" -ne 0 ]; then
  echo "FAIL: watch --stop の終了コードが ${code}"
  cat "${d}/wstop.out"
  fail=1
else
  watching=0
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
echo "OK: 定期の見張りが登録されて間隔 1m が出て、止めたあとも写しの表ごとの行数が見本と同じ"
exit 0
