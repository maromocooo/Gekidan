#!/usr/bin/env bash
# daihon-check: worker-error-text/s1-c1
# def-hash: sha256:9313efa55cbb1bc4c8f5655036ad0bf077b4b519771b4cb8d739a8e26b8e8dba
# 準備 E（見本 v2 の写し・偽の claude/codex）のあと、Claude Code が is_error:true の
# result を返したとき、kantoku fix --json の worker_error_text とログの「## CLI のエラー」
# 節にその文が残り、「## 標準出力」節にも返事の文が残るか確かめる。
set -u

ROOT="$(pwd)"
if [ ! -d "${ROOT}/Daihon/examples/v2" ]; then
  echo "見本 Daihon/examples/v2 が見つからないため、この環境では確かめられない"
  exit 77
fi
export PATH="${ROOT}/Daihon/examples/sample-project:${ROOT}/.tools/bin:${PATH}"
for c in kantoku jq git; do
  if ! command -v "${c}" >/dev/null 2>&1; then
    echo "${c} コマンドが見つからないため、この環境では確かめられない"
    exit 77
  fi
done

mkdir -p "${ROOT}/.tmp"
T="$(mktemp -d "${ROOT}/.tmp/try-wet.XXXXXX")" || { echo "NG: 一時フォルダを作れない"; exit 1; }
trap 'rm -rf "${T}"' EXIT
export KANTOKU_STATE_DIR="${T}/s" KANTOKU_DB_PATH="${T}/k.db" KANTOKU_STRONG_MODEL=none
export PATH="${T}/bin:${PATH}"

cp -R "${ROOT}/Daihon/examples/v2" "${T}/w" || { echo "NG: 見本の写しに失敗した"; exit 1; }
( cd "${T}/w" && git init -q && git add -A \
  && git -c user.name=t -c user.email=t@example.invalid commit -qm base ) \
  || { echo "NG: git の準備に失敗した"; exit 1; }

mkdir -p "${T}/bin"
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
  chmod +x "${T}/bin/${name}"
done

cat > "${T}/claude.out" <<'EOF'
{"type":"system","subtype":"init","model":"fake"}
{"type":"assistant","message":{"content":[{"type":"text","text":"FAKE-MID-2e6 を始めます"}]}}
{"type":"result","subtype":"success","is_error":true,"api_error_status":429,"api_error":"usage_limit_reached","result":"FAKE-ERR-41a: hit your session limit"}
EOF

( cd "${T}/w" && kantoku fix --scenario session-handoff --yes --no-model --max-retries 1 --worker claude --json > "${T}/out.json" 2> "${T}/fix.err" )
echo "kantoku fix の終了コード: $?"

fail=0
ng() { echo "NG: $1"; fail=1; }

calls=0
if [ -f "${T}/calls" ]; then calls="$(wc -l < "${T}/calls" | tr -d ' ')"; fi
[ "${calls}" = "1" ] || ng "\$T/calls が 1 行でない（${calls} 行）"

if ! jq -e . "${T}/out.json" >/dev/null 2>&1; then
  echo "NG: out.json が JSON として読めない: $(head -c 300 "${T}/out.json") / $(tail -n 3 "${T}/fix.err")"
  exit 1
fi

code="$(jq '.attempts[0].worker_exit_code' "${T}/out.json")"
[ "${code}" = "0" ] || ng "worker_exit_code が 0 でない（${code}）"

et="$(jq -r '.attempts[0].worker_error_text' "${T}/out.json")"
for s in FAKE-ERR-41a usage_limit_reached 429; do
  case "${et}" in
    *"${s}"*) : ;;
    *) ng "worker_error_text に ${s} が無い（${et}）" ;;
  esac
done

tr_rel="$(jq -r '.attempts[0].transcript' "${T}/out.json")"
L="${T}/w/${tr_rel}"
if [ -z "${tr_rel}" ] || [ "${tr_rel}" = "null" ] || [ ! -f "${L}" ]; then
  echo "NG: 試行のログが見つからない（transcript: ${tr_rel}）"
  exit 1
fi

n_err="$(grep -c '^## CLI のエラー' "${L}")"
if [ "${n_err}" != "1" ]; then
  ng "ログに「## CLI のエラー」で始まる行がちょうど 1 つでない（${n_err} 行）"
else
  err_ln="$(grep -n '^## CLI のエラー' "${L}" | head -n 1 | cut -d: -f1)"
  out_ln="$(grep -n '^## 標準出力' "${L}" | head -n 1 | cut -d: -f1)"
  if [ -z "${out_ln}" ]; then
    ng "ログに「## 標準出力」で始まる行が無い"
  elif [ "${err_ln}" -le "${out_ln}" ]; then
    ng "「## CLI のエラー」（${err_ln} 行め）が「## 標準出力」（${out_ln} 行め）より後ろにない"
  fi
fi

# 見出し $1 で始まる行から、次の「## 」で始まる行の手前まで（無ければ終わりまで）
section() {
  awk -v h="$1" '
    f && /^## / { exit }
    index($0, h) == 1 { f = 1; next }
    f { print }
  ' "${L}"
}

err_sec="$(section '## CLI のエラー')"
for s in FAKE-ERR-41a usage_limit_reached; do
  case "${err_sec}" in
    *"${s}"*) : ;;
    *) ng "ログの「## CLI のエラー」の節に ${s} が無い" ;;
  esac
done

out_sec="$(section '## 標準出力')"
case "${out_sec}" in
  *FAKE-ERR-41a*) : ;;
  *) ng "ログの「## 標準出力」の節に FAKE-ERR-41a が無い" ;;
esac

if [ "${fail}" != "0" ]; then
  echo "--- ログ ---"
  cat "${L}"
fi
exit "${fail}"
