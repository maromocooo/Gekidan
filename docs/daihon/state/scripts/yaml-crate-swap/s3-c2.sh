#!/usr/bin/env bash
# daihon-check: yaml-crate-swap/s3-c2
# def-hash: sha256:814279a2f9ce16f7cfe90eb5f8e725bc81d0452f6aac336c4d966826b15d9d4b
# Daihon/examples/v2 を一時フォルダに写し、作り直した daihon で
# daihon validate と daihon status --json を実行して、v2 の見本の
# 形式チェックの結果と各シナリオ・ペルソナ・先行調査の状態を確かめる。
set -u
export PATH="${HOME}/.cargo/bin:${PATH}"

for t in cargo jq; do
  if ! command -v "${t}" >/dev/null 2>&1; then
    echo "SKIP: ${t} が見つからない"
    exit 77
  fi
done
if [ ! -f Daihon/Cargo.toml ] || [ ! -d Daihon/examples/v2 ]; then
  echo "SKIP: Daihon/Cargo.toml か Daihon/examples/v2 が無い"
  exit 77
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

# daihon を作り直す（いまのコードで確かめる）
(cd Daihon && cargo build --release --offline --locked --bin daihon) >"${d}/build.log" 2>&1
bc=$?
if [ "${bc}" -ne 0 ]; then
  tail -n 30 "${d}/build.log"
  echo "NG: daihon の作り直し（cargo build）の終了コードが ${bc}"
  exit 1
fi
daihon="$(pwd)/Daihon/target/release/daihon"
if [ ! -x "${daihon}" ]; then
  echo "NG: 作り直した daihon が見つからない"
  exit 1
fi

mkdir -p "${d}/work"
cp -R Daihon/examples/v2/. "${d}/work/"

ng=0
fail() { echo "NG: $*"; ng=1; }

# validate
(cd "${d}/work" && "${daihon}" validate) >"${d}/validate.out" 2>&1
vc=$?
cat "${d}/validate.out"
[ "${vc}" -eq 0 ] || fail "validate の終了コードが ${vc}"
grep -q 'エラー 0 件' "${d}/validate.out" || fail "validate に「エラー 0 件」が無い"
grep -q '警告 2 件' "${d}/validate.out" || fail "validate に「警告 2 件」が無い"
grep -q 'V2-LIST-RISK-NOSPIKE' "${d}/validate.out" || fail "validate に V2-LIST-RISK-NOSPIKE の警告が無い"
grep -q 'V2-STATE-SCRIPT' "${d}/validate.out" || fail "validate に V2-STATE-SCRIPT の警告が無い"

# status --json
(cd "${d}/work" && "${daihon}" status --json) >"${d}/status.json" 2>"${d}/status.err"
sc=$?
if [ "${sc}" -ne 0 ]; then
  cat "${d}/status.err"
  fail "status --json の終了コードが ${sc}"
fi
if ! jq -e . "${d}/status.json" >/dev/null 2>&1; then
  fail "status --json の出力が JSON として読めない"
  exit 1
fi

scen() {
  local id="$1" want="$2" got
  got="$(jq -r --arg id "${id}" '[.scenarios[] | select(.id == $id) | .status] | if length == 0 then "(無い)" else .[0] end' "${d}/status.json")"
  if [ "${got}" = "${want}" ]; then
    echo "OK: シナリオ ${id} = ${got}"
  else
    fail "シナリオ ${id} の status が ${got}（期待は ${want}）"
  fi
}
scen session-start in_progress
scen session-handoff failed
scen done-notify ready_for_manual
scen hotkey-resume pending
scen session-archive undetailed
scen cloud-sync declined
scen session-share-link declined

pers() {
  local id="$1" want="$2" got
  got="$(jq -r --arg id "${id}" '[.personas[] | select(.id == $id) | .approval] | if length == 0 then "(無い)" else .[0] end' "${d}/status.json")"
  if [ "${got}" = "${want}" ]; then
    echo "OK: ペルソナ ${id} = ${got}"
  else
    fail "ペルソナ ${id} の approval が ${got}（期待は ${want}）"
  fi
}
pers solo-dev approved
pers two-machine-dev changed

spike() {
  local id="$1" want="$2" got
  got="$(jq -r --arg id "${id}" '[.spikes[] | select(.id == $id) | .deadline] | if length == 0 then "(無い)" else (.[0] | tostring) end' "${d}/status.json")"
  if [ "${got}" = "${want}" ]; then
    echo "OK: 先行調査 ${id} の deadline = ${got}"
  else
    fail "先行調査 ${id} の deadline が ${got}（期待は ${want}）"
  fi
}
spike notify-permission 2026-12-05
spike global-hotkey 2026-12-09

if [ "${ng}" -ne 0 ]; then
  exit 1
fi
echo "OK: validate はエラー 0 件・警告 2 件、status のシナリオ・ペルソナ・先行調査の値が期待どおり"
exit 0
