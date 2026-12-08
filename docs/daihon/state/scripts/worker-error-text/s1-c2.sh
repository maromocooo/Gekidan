#!/usr/bin/env bash
# daihon-check: worker-error-text/s1-c2
# def-hash: sha256:58d86e2aa828b540a9cd4072938e4dbcd4a56b3ed9a9823a5e2a56698aa796eb
# 準備 E を 2 回して（T1・T2）、T1 は is_error:true、T2 は is_error:false の result を
# 偽の claude に返させる。T2 では worker_error_text が空、ログの「## CLI のエラー」節が空、
# 「## 標準出力」節に返事の文が残り、[.merge, .rechecked] が T1 と同じか確かめる。
set -u

ROOT="$(pwd)"
if [ ! -d "${ROOT}/Daihon/examples/v2" ]; then
  echo "見本 Daihon/examples/v2 が見つからないため、この環境では確かめられない"
  exit 77
fi
BASE_PATH="${ROOT}/Daihon/examples/sample-project:${ROOT}/.tools/bin:${PATH}"
for c in kantoku jq git; do
  if ! PATH="${BASE_PATH}" command -v "${c}" >/dev/null 2>&1; then
    echo "${c} コマンドが見つからないため、この環境では確かめられない"
    exit 77
  fi
done

mkdir -p "${ROOT}/.tmp"
T1=""
T2=""
cleanup() {
  if [ -n "${T1}" ]; then rm -rf "${T1}"; fi
  if [ -n "${T2}" ]; then rm -rf "${T2}"; fi
}
trap cleanup EXIT

# 準備 E。作った一時フォルダの場所を $1 の名前の変数（T1 か T2）に入れる。
prep_e() {
  local T
  T="$(mktemp -d "${ROOT}/.tmp/try-wet.XXXXXX")" || return 1
  eval "$1=\"\${T}\""
  cp -R "${ROOT}/Daihon/examples/v2" "${T}/w" || return 1
  ( cd "${T}/w" && git init -q && git add -A \
    && git -c user.name=t -c user.email=t@example.invalid commit -qm base ) || return 1
  mkdir -p "${T}/bin"
  local name
  for name in claude codex; do
    cat > "${T}/bin/${name}" <<EOF
#!/bin/sh
if [ "\${1:-}" = "--version" ]; then
  echo "0.0.0 (fake)"
  exit 0
fi
echo "${name}" >> "${T}/calls"
cat "${T}/${name}.out" 2>/dev/null
if [ -f "${T}/${name}.err" ]; then cat "${T}/${name}.err" >&2; fi
if [ -f "${T}/${name}.exit" ]; then exit "\$(cat "${T}/${name}.exit")"; fi
exit 0
EOF
    chmod +x "${T}/bin/${name}" || return 1
  done
}

prep_e T1 || { echo "NG: 1 回めの準備 E に失敗した"; exit 1; }
prep_e T2 || { echo "NG: 2 回めの準備 E に失敗した"; exit 1; }

cat > "${T1}/claude.out" <<'EOF'
{"type":"system","subtype":"init","model":"fake"}
{"type":"assistant","message":{"content":[{"type":"text","text":"FAKE-MID-2e6 を始めます"}]}}
{"type":"result","subtype":"success","is_error":true,"api_error_status":429,"api_error":"usage_limit_reached","result":"FAKE-ERR-41a: hit your session limit"}
EOF
cat > "${T2}/claude.out" <<'EOF'
{"type":"system","subtype":"init","model":"fake"}
{"type":"assistant","message":{"content":[{"type":"text","text":"FAKE-MID-2e6 を始めます"}]}}
{"type":"result","subtype":"success","is_error":false,"result":"FAKE-OK-5d2: hit your session limit の話を README に書いた"}
EOF

# それぞれの準備の環境のまま kantoku fix を実行する（終了コードは問わない）
run_fix() {
  local T="$1"
  ( export KANTOKU_STATE_DIR="${T}/s" KANTOKU_DB_PATH="${T}/k.db" KANTOKU_STRONG_MODEL=none
    export PATH="${T}/bin:${BASE_PATH}"
    cd "${T}/w" && kantoku fix --scenario session-handoff --yes --no-model --max-retries 1 --worker claude --json > "${T}/out.json" 2> "${T}/fix.err" )
  echo "kantoku fix の終了コード（$(basename "${T}")）: $?"
}
run_fix "${T1}"
run_fix "${T2}"

for T in "${T1}" "${T2}"; do
  if ! jq -e . "${T}/out.json" >/dev/null 2>&1; then
    echo "NG: $(basename "${T}")/out.json が JSON として読めない: $(head -c 300 "${T}/out.json") / $(tail -n 3 "${T}/fix.err")"
    exit 1
  fi
done

fail=0
ng() { echo "NG: $1"; fail=1; }

# T2: worker_error_text が空の文字列
et_type="$(jq -r '.attempts[0].worker_error_text | type' "${T2}/out.json")"
et="$(jq -r '.attempts[0].worker_error_text' "${T2}/out.json")"
if [ "${et_type}" != "string" ] || [ -n "${et}" ]; then
  ng "T2 の worker_error_text が空の文字列でない（型: ${et_type}、値: ${et}）"
fi

tr_rel="$(jq -r '.attempts[0].transcript' "${T2}/out.json")"
L="${T2}/w/${tr_rel}"
if [ -z "${tr_rel}" ] || [ "${tr_rel}" = "null" ] || [ ! -f "${L}" ]; then
  echo "NG: T2 の試行のログが見つからない（transcript: ${tr_rel}）"
  exit 1
fi

# 見出し $1 で始まる行から、次の「## 」で始まる行の手前まで（無ければ終わりまで）
section() {
  awk -v h="$1" '
    f && /^## / { exit }
    index($0, h) == 1 { f = 1; next }
    f { print }
  ' "${L}"
}

if ! grep -q '^## CLI のエラー' "${L}"; then
  ng "T2 のログに「## CLI のエラー」で始まる行が無い"
else
  err_sec="$(section '## CLI のエラー')"
  if printf '%s\n' "${err_sec}" | grep -q '[^[:space:]]'; then
    ng "T2 のログの「## CLI のエラー」の節に空白でない行がある: $(printf '%s\n' "${err_sec}" | grep '[^[:space:]]' | head -n 3 | tr '\n' ' ')"
  fi
fi

if ! grep -q '^## 標準出力' "${L}"; then
  ng "T2 のログに「## 標準出力」で始まる行が無い"
else
  out_sec="$(section '## 標準出力')"
  case "${out_sec}" in
    *FAKE-OK-5d2*) : ;;
    *) ng "T2 のログの「## 標準出力」の節に FAKE-OK-5d2 が無い" ;;
  esac
fi

# [.merge, .rechecked] が T1 と T2 で同じ
v1="$(jq -c '[.merge, .rechecked]' "${T1}/out.json")"
v2="$(jq -c '[.merge, .rechecked]' "${T2}/out.json")"
if [ "${v1}" != "${v2}" ]; then
  ng "[.merge, .rechecked] が T1 と T2 で違う（T1: ${v1} / T2: ${v2}）"
fi

if [ "${fail}" != "0" ]; then
  echo "--- T2 のログ ---"
  cat "${L}"
fi
exit "${fail}"
