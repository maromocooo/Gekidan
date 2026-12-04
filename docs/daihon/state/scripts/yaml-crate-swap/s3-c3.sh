#!/usr/bin/env bash
# daihon-check: yaml-crate-swap/s3-c3
# def-hash: sha256:311a6225ac835d802b633c87710c263a13d574c2905cbe0a29c0cc5973e3186c
# Daihon/examples を一時フォルダに写し、作り直した daihon で daihon status --json を実行して、
# v1 の見本の 3 本のシナリオの title・priority・状態・記録・依存を確かめる。
# 終了コード: 0 = 通った / 77 = この環境では実行できない / それ以外 = 落ちた
set -u
export PATH="${HOME}/.cargo/bin:${PATH}"

for t in cargo jq; do
  if ! command -v "${t}" >/dev/null 2>&1; then
    echo "SKIP: ${t} が見つからない"
    exit 77
  fi
done
if [ ! -f Daihon/Cargo.toml ] || [ ! -d Daihon/examples/scenarios ]; then
  echo "SKIP: Daihon/Cargo.toml か Daihon/examples/scenarios が無い"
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
cp -R Daihon/examples/. "${d}/work/"

(cd "${d}/work" && "${daihon}" status --json) >"${d}/status.json" 2>"${d}/status.err"
sc=$?
if [ "${sc}" -ne 0 ]; then
  cat "${d}/status.err"
  echo "NG: daihon status --json の終了コードが ${sc}"
  exit 1
fi
if ! jq -e . "${d}/status.json" >/dev/null 2>&1; then
  head -c 2000 "${d}/status.json"
  echo "NG: daihon status --json の出力が JSON として読めない"
  exit 1
fi

# シナリオの並び（配列そのもの、または .scenarios）
SC='(if type == "array" then . else (.scenarios // []) end)'

fail=0
ng() { echo "NG: $*"; fail=1; }

# front matter の 1 項目の値を取り出す（前後の引用符は外す）
fm_value() {
  awk -v key="$2" -v q="'" '
    NR == 1 && $0 == "---" { infm = 1; next }
    infm && $0 == "---" { exit }
    infm && index($0, key ": ") == 1 {
      v = substr($0, length(key) + 3)
      sub(/[ \t]+$/, "", v)
      if (length(v) >= 2 && ((substr(v, 1, 1) == "\"" && substr(v, length(v), 1) == "\"") || (substr(v, 1, 1) == q && substr(v, length(v), 1) == q))) { v = substr(v, 2, length(v) - 2) }
      print v
      exit
    }
  ' "$1"
}

n=0
for f in "${d}"/work/scenarios/*.md; do
  [ -f "${f}" ] || continue
  id="$(fm_value "${f}" id)"
  title="$(fm_value "${f}" title)"
  prio="$(fm_value "${f}" priority)"
  [ -n "${id}" ] || continue
  n=$((n + 1))
  found="$(jq --arg id "${id}" "${SC}"' | map(select(.id == $id)) | length' "${d}/status.json")"
  if [ "${found}" != "1" ]; then
    ng "status に ${id} が 1 つだけ出ていない（${found} 件）"
    continue
  fi
  stitle="$(jq -r --arg id "${id}" "${SC}"' | map(select(.id == $id))[0] | if has("title") then (.title | tostring) else "<title の項目なし>" end' "${d}/status.json")"
  sprio="$(jq -r --arg id "${id}" "${SC}"' | map(select(.id == $id))[0] | if has("priority") then (.priority | tostring) else "<priority の項目なし>" end' "${d}/status.json")"
  if [ "${stitle}" != "${title}" ]; then
    ng "${id} の title が front matter の title と違う: status=[${stitle}] front matter=[${title}]"
  else
    echo "OK: ${id} の title が front matter と同じ（${title}）"
  fi
  if [ "${sprio}" != "${prio}" ]; then
    ng "${id} の priority が front matter と違う: status=[${sprio}] front matter=[${prio}]"
  else
    echo "OK: ${id} の priority が ${prio}"
  fi
done
if [ "${n}" -ne 3 ]; then
  ng "scenarios/ のシナリオのファイルが 3 本ではない（${n} 本）"
fi

st() {
  jq -r --arg id "$1" "${SC}"' | map(select(.id == $id))[0].status // "<なし>"' "${d}/status.json"
}
s="$(st rio-herdr-cross-machine)"
if [ "${s}" = "failed" ]; then echo "OK: rio-herdr-cross-machine が failed"; else ng "rio-herdr-cross-machine の status が ${s}"; fi
s="$(st sample-project-workflow)"
if [ "${s}" = "pending" ]; then echo "OK: sample-project-workflow が pending"; else ng "sample-project-workflow の status が ${s}"; fi

rec="$(jq -c "${SC}"' | map(select(.id == "rio-herdr-cross-machine"))[0] | [.. | objects | select(.id? == "s1-c1") | .record] | first' "${d}/status.json")"
by="$(printf '%s' "${rec}" | jq -r '.by? // "<なし>"')"
actor="$(printf '%s' "${rec}" | jq -r '.actor? // "<なし>"')"
at="$(printf '%s' "${rec}" | jq -r '.at? // "<なし>"')"
if [ "${by}" = "legacy" ] && [ "${actor}" = "codex" ] && [ "${at}" = "2026-11-25T09:30:00+09:00" ]; then
  echo "OK: s1-c1 の記録が by=legacy actor=codex at=2026-11-25T09:30:00+09:00"
else
  ng "rio-herdr-cross-machine の s1-c1 の記録が違う: by=${by} actor=${actor} at=${at}"
fi

# 依存（parent・blocked_by_parent・blocked_by・after・depends_on のどこか）に親が出るか
dep="$(jq -r "${SC}"' | map(select(.id == "rio-herdr-reconnect-latency"))[0]
  | [ (.parent, .blocked_by_parent, .blocked_by, .after, .depends_on) | select(. != null) | .. | scalars | tostring ]
  | index("rio-herdr-cross-machine") != null' "${d}/status.json")"
if [ "${dep}" = "true" ]; then
  echo "OK: rio-herdr-reconnect-latency の依存に rio-herdr-cross-machine が出る"
else
  ng "rio-herdr-reconnect-latency の依存に rio-herdr-cross-machine が出ない"
fi

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
echo "PASS: v1 の見本の status --json が期待どおり"
exit 0
