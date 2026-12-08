#!/usr/bin/env bash
# daihon-check: worker-error-text/s2-c1
# def-hash: sha256:878019ff3d805a2c96dd64bde5b81a428b637add37a5ce67ce99d8f48c728bc8
# 準備 E（見本 v2 の写し・偽の claude/codex）のあと、Codex が返事の文のあとに error と
# turn.failed の行を出して 1 で終わったとき、kantoku fix --json の worker_error_text と
# ログの「## CLI のエラー」節にエラーの文だけが残り、「## 標準出力」節に返事の文だけが残るか確かめる。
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

cat > "${T}/codex.out" <<'EOF'
{"type":"thread.started","thread_id":"fake"}
{"type":"item.completed","item":{"id":"i1","type":"agent_message","text":"FAKE-MSG-8b3 途中まで直した"}}
{"type":"error","message":"FAKE-CX-77e: hit your usage limit."}
{"type":"turn.failed","error":{"message":"FAKE-CX-77e: hit your usage limit."}}
EOF
echo 1 > "${T}/codex.exit"

( cd "${T}/w" && kantoku fix --scenario session-handoff --yes --no-model --max-retries 1 --worker codex --json > "${T}/out.json" 2> "${T}/fix.err" )
echo "kantoku fix の終了コード: $?"

fail=0
ng() { echo "NG: $1"; fail=1; }

if ! jq -e . "${T}/out.json" >/dev/null 2>&1; then
  echo "NG: out.json が JSON として読めない: $(head -c 300 "${T}/out.json") / $(tail -n 3 "${T}/fix.err")"
  exit 1
fi

code="$(jq '.attempts[0].worker_exit_code' "${T}/out.json")"
[ "${code}" = "1" ] || ng "worker_exit_code が 1 でない（${code}）"

et="$(jq -r '.attempts[0].worker_error_text' "${T}/out.json")"
case "${et}" in
  *FAKE-CX-77e*) : ;;
  *) ng "worker_error_text に FAKE-CX-77e が無い（${et}）" ;;
esac
case "${et}" in
  *FAKE-MSG-8b3*) ng "worker_error_text に FAKE-MSG-8b3 がある（${et}）" ;;
esac

tr_rel="$(jq -r '.attempts[0].transcript' "${T}/out.json")"
L="${T}/w/${tr_rel}"
if [ -z "${tr_rel}" ] || [ "${tr_rel}" = "null" ] || [ ! -f "${L}" ]; then
  echo "NG: 試行のログが見つからない（transcript: ${tr_rel}）"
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
  ng "ログに「## CLI のエラー」の見出しが無い"
else
  err_sec="$(section '## CLI のエラー')"
  case "${err_sec}" in
    *FAKE-CX-77e*) : ;;
    *) ng "ログの「## CLI のエラー」の節に FAKE-CX-77e が無い" ;;
  esac
  case "${err_sec}" in
    *FAKE-MSG-8b3*) ng "ログの「## CLI のエラー」の節に FAKE-MSG-8b3 がある" ;;
  esac
fi

if ! grep -q '^## 標準出力' "${L}"; then
  ng "ログに「## 標準出力」の見出しが無い"
else
  out_sec="$(section '## 標準出力')"
  case "${out_sec}" in
    *FAKE-MSG-8b3*) : ;;
    *) ng "ログの「## 標準出力」の節に FAKE-MSG-8b3 が無い" ;;
  esac
  case "${out_sec}" in
    *FAKE-CX-77e*) ng "ログの「## 標準出力」の節に FAKE-CX-77e がある" ;;
  esac
fi

if [ "${fail}" != "0" ]; then
  echo "--- ログ ---"
  cat "${L}"
fi
exit "${fail}"
