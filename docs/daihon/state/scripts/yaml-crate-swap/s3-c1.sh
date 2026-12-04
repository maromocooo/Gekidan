#!/usr/bin/env bash
# daihon-check: yaml-crate-swap/s3-c1
# def-hash: sha256:405305e672fa2709234e08bd820cc3bf42b3500c7e365f4120b754ab6d4cd948
# Daihon を作り直し（cargo build --release --offline --locked）、リポジトリのルートで
# daihon validate と daihon status --json を実行して、Gekidan 自身の台本が
# 書かれたとおりに読めるかを確かめる。
set -u
export PATH="${HOME}/.cargo/bin:${PATH}"

for t in cargo jq; do
  if ! command -v "${t}" >/dev/null 2>&1; then
    echo "SKIP: ${t} が見つからない"
    exit 77
  fi
done
if [ ! -f Daihon/Cargo.toml ] || [ ! -d docs/daihon ]; then
  echo "SKIP: Daihon/Cargo.toml か docs/daihon が無い"
  exit 77
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

# daihon を作り直す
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

ng=0
fail() { echo "NG: $*"; ng=1; }

# 前後の空白と、囲みの引用符を外す
unq() {
  sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//' \
      -e 's/^"\(.*\)"$/\1/' -e "s/^'\\(.*\\)'\$/\\1/"
}
# front matter（先頭の --- から次の --- まで）のキーの値
fm() {
  awk -v k="$2" '
    NR==1 { if ($0 != "---") exit; next }
    $0 == "---" { exit }
    index($0, k ":") == 1 { print substr($0, length(k) + 2); exit }
  ' "$1" | unq
}

# --- validate ---
"${daihon}" validate >"${d}/validate.out" 2>&1
vc=$?
if [ "${vc}" -ne 0 ]; then
  fail "daihon validate の終了コードが ${vc}"
fi
if ! grep -q 'エラー 0 件' "${d}/validate.out"; then
  fail "validate の出力に「エラー 0 件」が無い"
fi
for code in V2-LAYOUT-VERSION V2-PERSONA-FM V2-DETAIL-FM V2-SPIKE-FM; do
  if grep -q -- "${code}" "${d}/validate.out"; then
    fail "validate に ${code} の指摘がある"
  fi
done
if [ "${ng}" -ne 0 ]; then
  head -n 40 "${d}/validate.out"
fi

# --- status --json ---
"${daihon}" status --json >"${d}/status.json" 2>"${d}/status.err"
sc=$?
if [ "${sc}" -ne 0 ] || ! jq -e . "${d}/status.json" >/dev/null 2>&1; then
  head -n 20 "${d}/status.err"
  fail "daihon status --json が終了コード ${sc} で、JSON として読めない"
  exit 1
fi

project="$(jq -r '.project' "${d}/status.json")"
title="$(jq -r '.title' "${d}/status.json")"
[ "${project}" = "gekidan" ] || fail "project が gekidan でなく [${project}]"
[ "${title}" = "Gekidan" ] || fail "title が Gekidan でなく [${title}]"

want_name="$(fm docs/daihon/personas/solo-dev.md name)"
got_name="$(jq -r '[.personas[]? | select(.id == "solo-dev") | .name][0] // "(無い)"' "${d}/status.json")"
if [ -z "${want_name}" ]; then
  fail "docs/daihon/personas/solo-dev.md に name: が無い"
elif [ "${got_name}" != "${want_name}" ]; then
  fail "personas の solo-dev の name が [${got_name}] で、ファイルの name: [${want_name}] と違う"
fi

# spikes: 数と deadline
nfiles=0
for f in docs/daihon/spikes/*.md; do
  [ -f "${f}" ] || continue
  nfiles=$((nfiles + 1))
  id="$(fm "${f}" id)"
  [ -n "${id}" ] || id="$(basename "${f}" .md)"
  want_dl="$(fm "${f}" deadline)"
  got_dl="$(jq -r --arg id "${id}" '[.spikes[]? | select(.id == $id) | .deadline][0] // "(無い)"' "${d}/status.json")"
  if ! printf '%s\n' "${want_dl}" | grep -Eq '^[0-9]{4}-[0-9]{2}-[0-9]{2}$'; then
    fail "${f} の deadline: が YYYY-MM-DD でない [${want_dl}]"
  elif [ "${got_dl}" != "${want_dl}" ]; then
    fail "spikes の ${id} の deadline が [${got_dl}] で、ファイルの deadline: [${want_dl}] と違う"
  fi
done
nspikes="$(jq '.spikes | length' "${d}/status.json")"
if [ "${nspikes}" != "${nfiles}" ]; then
  fail "spikes が ${nspikes} 件で、docs/daihon/spikes/ のファイル ${nfiles} 個と数が違う"
fi
bad_dl="$(jq -r '.spikes[]? | select((.deadline // "" | tostring | test("^[0-9]{4}-[0-9]{2}-[0-9]{2}$")) | not) | .id' "${d}/status.json")"
if [ -n "${bad_dl}" ]; then
  fail "deadline が YYYY-MM-DD の文字でない spikes: ${bad_dl}"
fi

# scenarios の id の集まり
awk '
  /^## / { s = ($0 == "## シナリオ" || $0 == "## 見送り"); next }
  s && /^- `[^`]+`/ { sub(/^- `/, ""); sub(/`.*/, ""); print }
' docs/daihon/scenarios.md | sort -u >"${d}/want_ids.txt"
jq -r '.scenarios[]?.id' "${d}/status.json" | sort -u >"${d}/got_ids.txt"
if [ ! -s "${d}/want_ids.txt" ]; then
  fail "scenarios.md から id を 1 つも読めなかった"
elif ! cmp -s "${d}/want_ids.txt" "${d}/got_ids.txt"; then
  fail "scenarios の id の集まりが scenarios.md と違う（< scenarios.md だけ、> status だけ）"
  diff "${d}/want_ids.txt" "${d}/got_ids.txt" | grep '^[<>]' | head -n 20
fi

if [ "${ng}" -ne 0 ]; then
  exit 1
fi
nids="$(wc -l <"${d}/want_ids.txt" | tr -d ' ')"
echo "OK: validate は終了コード 0・エラー 0 件で V2-*-FM 等の指摘なし。project=gekidan、title=Gekidan、solo-dev の name 一致、spikes ${nfiles} 件の deadline 一致、scenarios の id ${nids} 個が scenarios.md と一致"
exit 0
