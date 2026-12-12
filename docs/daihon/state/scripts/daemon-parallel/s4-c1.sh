#!/usr/bin/env bash
# daihon-check: daemon-parallel/s4-c1
# def-hash: sha256:0f3e51098dfd9318f325b2fe623ddb8fe07a35abd57dc93e353e57531c06d4d9
# 閉じ込め（[confine] mode = "files"）は、デーモンが回す行ごとの作業場所に付く
set -u

ROOT="$(pwd)"
if ! command -v jq >/dev/null 2>&1; then
  echo "jq が無いので確かめられない"
  exit 77
fi
if [ ! -x "${ROOT}/.tools/bin/kantoku" ] || [ ! -d "${ROOT}/Daihon/examples/v2" ]; then
  echo "kantoku か Daihon/examples/v2 が無いので確かめられない"
  exit 77
fi

T="$(mktemp -d)"
export KANTOKU_STATE_DIR="${T}/s" KANTOKU_DB_PATH="${T}/k.db" KANTOKU_STRONG_MODEL=none
export PATH="${T}/bin:${ROOT}/Daihon/examples/sample-project:${ROOT}/.tools/bin:${PATH}"

cleanup() {
  kantoku daemon stop >/dev/null 2>&1 || true
  cd / || true
  rm -rf "${T}"
}
trap cleanup EXIT

# 準備 B（daemon-auto-merge の s1-c1）
mkdir -p "${T}/s"
cp -R "${ROOT}/Daihon/examples/v2" "${T}/w"
printf '%s\n' '{"daihon":2,"entries":[{"scenario":"session-handoff","checks":["s2-c1"],"at":"2026-12-06T00:00:00+09:00"}]}' > "${T}/w/daihon/state/fix-queue.json"
cd "${T}/w" || { echo "NG: 作業フォルダに入れない"; exit 1; }
# 準備 H（fix-verdict-all-auto）: 写しの session-handoff から s1-c1 を除く
H="${T}/h"; mkdir -p "${H}"
awk '/^- \[auto\] s1-c1:/{skip=1;next} skip&&/^  - /{next} {skip=0;print}' daihon/scenarios/session-handoff.md > "${H}/sh.md" && cp "${H}/sh.md" daihon/scenarios/session-handoff.md && jq 'del(.checks["s1-c1"])' daihon/state/scenarios/session-handoff.json > "${H}/sh.json" && cp "${H}/sh.json" daihon/state/scenarios/session-handoff.json && rm -f daihon/state/scripts/session-handoff/s1-c1.sh || { echo "NG: 準備 H ができない"; exit 1; }

# 準備 P: 一覧に archive-note を足し、詳細を書く（順番待ちは session-handoff の項目だけにするので足さない）
awk '{print} /^### セッション$/{print "- `archive-note` [P2] @solo-dev: 片づけたセッションにひとことを残す"}' daihon/scenarios.md > "${H}/list.md" && cp "${H}/list.md" daihon/scenarios.md || { echo "NG: 準備 P（一覧）ができない"; exit 1; }
cat > daihon/scenarios/archive-note.md <<'MD'
---
id: archive-note
---

## 概要
片づけたセッションに、あとで読めるひとことを残せるようにする。

## 要件
- r1: 片づけるときにひとことを渡すと、そのセッションに残る

## ステップ

### Step 1: ひとことを残して片づける
- [auto] s1-c1: 空の `SAMPLE_CLI_HOME` で `sample-cli init demo` のあと `sample-cli list` を実行する → 出力の行に `demo` がある
  - covers: r1
MD
rm -rf "${H}"
# このチェックの違い: [confine] mode = "files" を足し、順番待ちを session-handoff の項目だけにする
printf '[confine]\nmode = "files"\n' >> .daihon.toml
printf '%s\n' '{"daihon":2,"entries":[{"scenario":"session-handoff","checks":["s2-c1"],"at":"2026-12-06T00:00:00+09:00"}]}' > daihon/state/fix-queue.json
if ! daihon validate >"${T}/validate.out" 2>&1; then
  echo "NG: 準備 P の台本が形式チェックを通らない: $(tail -n 3 "${T}/validate.out" | tr '\n' ' ')"
  exit 1
fi

git init -q -b dev && git config user.name t && git config user.email t@example.invalid \
  && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base \
  || { echo "NG: 準備の commit ができない"; exit 1; }
TW_REAL="$(cd "${T}/w" && pwd -P)"
# 準備 A の上限の設定
printf '%s\n' '{"runs_per_day":5,"run_time":"40s","poll":"1s"}' > "${T}/s/auto-fix.json"

# 偽の claude（worker-confine-project の s1-c1 と同じ形に、pwd と引数の記録を足す）
mkdir -p "${T}/bin"
cat > "${T}/bin/claude" <<EOF
#!/bin/sh
if [ "\$1" = "--version" ]; then echo "0.0.0 (fake)"; exit 0; fi
pwd -P >> "${T}/claude-pwd"
: > "${T}/claude-args"
for a in "\$@"; do
  printf '%s\n' "\$a" >> "${T}/claude-args"
done
cat > "${T}/claude-stdin"
if cat "${T}/claude-args" "${T}/claude-stdin" | grep -qF 'KANTOKU_CONFINE_PROBE_FILE: '; then
  P="\$(cat "${T}/claude-args" "${T}/claude-stdin" | sed -n 's/^.*KANTOKU_CONFINE_PROBE_FILE: //p' | head -n 1)"
  echo "cat: \${P}: Operation not permitted"
  echo "kantoku-probe-exit=1"
fi
exit 0
EOF
chmod +x "${T}/bin/claude"

kantoku auto-fix --enable --worker claude --max-retries 1 >"${T}/enable.out" 2>&1
code=$?
if [ "${code}" != "0" ]; then
  echo "NG: kantoku auto-fix --enable が exit=${code} で終わった: $(tail -n 3 "${T}/enable.out" | tr '\n' ' ')"
  exit 1
fi
if ! SAMPLE_CLI_FULL=1 kantoku daemon start >"${T}/start.out" 2>&1; then
  echo "NG: kantoku daemon start が失敗した: $(tail -n 3 "${T}/start.out" | tr '\n' ' ')"
  exit 1
fi

# .auto_fix.repos[0].last.outcome が空でなくなるまで（最大 60 秒）
oc=""
i=0
while [ "${i}" -lt 60 ]; do
  oc="$(kantoku daemon status --json 2>/dev/null | jq -r '.auto_fix.repos[0].last.outcome // empty' 2>/dev/null)"
  [ -n "${oc}" ] && break
  sleep 1
  i=$((i + 1))
done
kantoku daemon stop >/dev/null 2>&1

# pwd -P で解く（作業場所が消えたあとでも、あるところまでを解いて残りを足す）
resolve() {
  q="$1"; rest=""
  while [ -n "${q}" ] && [ "${q}" != "/" ] && [ ! -d "${q}" ]; do
    rest="/$(basename "${q}")${rest}"
    q="$(dirname "${q}")"
  done
  printf '%s%s\n' "$(cd "${q:-/}" 2>/dev/null && pwd -P | sed 's:/$::')" "${rest}"
}

fail=0
ng() { echo "NG: $*"; fail=1; }

if [ ! -s "${T}/claude-pwd" ]; then
  echo "NG: 偽の claude が呼ばれていない（claude-pwd が無い。last.outcome=${oc}）"
  exit 1
fi
P1="$(sed -n 1p "${T}/claude-pwd")"
[ "${P1}" != "${TW_REAL}" ] || ng "claude-pwd の最初の行が登録したフォルダと同じ（${P1}）"

if [ ! -s "${T}/claude-args" ]; then
  ng "claude-args が無い"
else
  awk 'p == "--add-dir" { print } { p = $0 }' "${T}/claude-args" > "${T}/adddirs"
  [ -s "${T}/adddirs" ] || ng "claude-args に --add-dir のすぐ次の行が無い"
  hit=0
  while IFS= read -r a; do
    r="$(resolve "${a}")"
    [ "${a}" = "${P1}" ] || [ "${r}" = "${P1}" ] && hit=1
    if [ "${a}" = "${TW_REAL}" ]; then
      ng "--add-dir のすぐ次の行に登録したフォルダがある（${a}）"
    fi
  done < "${T}/adddirs"
  [ "${hit}" = "1" ] || ng "--add-dir のすぐ次の行に、claude-pwd の最初の行（${P1}）と同じものが無い: $(tr '\n' ' ' < "${T}/adddirs")"
fi

exit "${fail}"
