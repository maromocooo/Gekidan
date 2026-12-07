#!/usr/bin/env bash
# daihon-check: fix-tool-fresh/s2-c3
# def-hash: sha256:4b0f04850b16591740f0c7ce70ca030e2b0387d071d9fdae222909e6207104ab
# 見本の台本を写した中に tools/daihon-src を置き、PATH の先頭に偽の daihon と偽の sakka を置く。
# どちらも source は $D/outside（ルートの外）、source_check は different。kantoku fix を --json なしと --json 付きで（別の写しで）回す。
# 写しは commit の前に、fix-verdict-all-auto の s2-c1 の準備 H で session-handoff/s1-c1 を除いておく。
# 終了コード 0・最後の行が「判定: merge してよい」・「違う」と daihon/sakka を含む行が無い・JSON の tools=[] と rechecked=true を確かめる。
set -u

export PATH="${HOME}/Gekidan/.tools/bin:${HOME}/.cargo/bin:${PATH}"

root="$(pwd)"
src="${root}/Daihon/examples/v2"
sample="${root}/Daihon/examples/sample-project"
if ! command -v kantoku >/dev/null 2>&1; then echo "kantoku が見つからない"; exit 77; fi
if ! command -v git >/dev/null 2>&1; then echo "git が見つからない"; exit 77; fi
if ! command -v jq >/dev/null 2>&1; then echo "jq が見つからない"; exit 77; fi
if [ ! -d "${src}" ]; then echo "Daihon/examples/v2 が見つからない"; exit 77; fi
if [ ! -x "${sample}/sample-cli" ]; then echo "Daihon/examples/sample-project/sample-cli が見つからない"; exit 77; fi

fail=0
ng() { echo "NG: $1"; fail=1; }

# 1 回分の準備: $1 = 一時フォルダ D。D/w に写しを作り、D/bin に偽の daihon と sakka を置く。
prepare() {
  local dd="$1"
  local w="${dd}/w"
  cp -R "${src}" "${w}" || return 1
  mkdir -p "${w}/tools/daihon-src" || return 1
  echo x > "${w}/tools/daihon-src/lib.rs" || return 1
  # 準備 H（fix-verdict-all-auto の s2-c1）: 写しの session-handoff から s1-c1 を、定義・記録・再実行用スクリプトの 3 つとも除く
  local h="${dd}/h"
  mkdir -p "${h}" || return 1
  ( cd "${w}" \
    && awk '/^- \[auto\] s1-c1:/{skip=1;next} skip&&/^  - /{next} {skip=0;print}' daihon/scenarios/session-handoff.md > "${h}/sh.md" \
    && cp "${h}/sh.md" daihon/scenarios/session-handoff.md \
    && jq 'del(.checks["s1-c1"])' daihon/state/scenarios/session-handoff.json > "${h}/sh.json" \
    && cp "${h}/sh.json" daihon/state/scenarios/session-handoff.json \
    && rm -f daihon/state/scripts/session-handoff/s1-c1.sh ) || return 1
  ( cd "${w}" && git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base ) || return 1
  local outside="${dd}/outside"
  local a64 b64
  a64="$(printf 'a%.0s' $(seq 1 64))"
  b64="$(printf 'b%.0s' $(seq 1 64))"
  mkdir -p "${dd}/bin" || return 1
  local name
  for name in daihon sakka; do
    cat > "${dd}/bin/${name}" <<EOF
#!/bin/sh
if [ "\$#" -eq 2 ] && [ "\$1" = "build-info" ] && [ "\$2" = "--json" ]; then
  printf '%s\n' '{"name":"${name}","version":"0.1.0","commit":"abcdef0123456789abcdef0123456789abcdef01","source":"${outside}","source_hash":"sha256:${a64}","source_hash_now":"sha256:${b64}","source_check":"different"}'
  exit 0
fi
exit 2
EOF
    chmod +x "${dd}/bin/${name}" || return 1
  done
}

d1="$(mktemp -d)"
d2="$(mktemp -d)"
trap 'rm -rf "${d1}" "${d2}"' EXIT

prepare "${d1}" || { echo "1 回目の準備に失敗"; exit 1; }
prepare "${d2}" || { echo "2 回目の準備に失敗"; exit 1; }

( cd "${d1}/w" && SAMPLE_CLI_FULL=1 PATH="${d1}/bin:${sample}:${PATH}" kantoku fix --scenario session-handoff --yes --no-model --max-retries 1 --worker "cmd:touch fixed.txt" > "${d1}/out.txt" 2> "${d1}/err.txt" )
code1=$?
( cd "${d2}/w" && SAMPLE_CLI_FULL=1 PATH="${d2}/bin:${sample}:${PATH}" kantoku fix --scenario session-handoff --yes --no-model --max-retries 1 --worker "cmd:touch fixed.txt" --json > "${d2}/out.json" 2> "${d2}/err.txt" )
code2=$?
echo "kantoku fix の終了コード: --json なし ${code1}、--json 付き ${code2}"

# 1. どちらの終了コードも 0
[ "${code1}" -eq 0 ] || ng "--json なしの終了コードが 0 でない（${code1}）"
[ "${code2}" -eq 0 ] || ng "--json 付きの終了コードが 0 でない（${code2}）"

# 2. 標準出力（--json なし）の最後の空でない行
last="$(grep -v '^[[:space:]]*$' "${d1}/out.txt" | tail -n 1)"
case "${last}" in
  "判定: merge してよい"*) ;;
  *) ng "最後の空でない行が「判定: merge してよい」で始まらない: ${last}" ;;
esac

# 3. 「違う」と、daihon か sakka をどちらも含む行が無い
bad="$(grep '違う' "${d1}/out.txt" | grep -E 'daihon|sakka')"
[ -z "${bad}" ] || ng "「違う」と daihon か sakka を含む行がある: ${bad}"

# 4. JSON
if ! jq -e . "${d2}/out.json" >/dev/null 2>&1; then
  ng "--json の出力が JSON として読めない"
else
  tools="$(jq -c '.tools' "${d2}/out.json")"
  [ "${tools}" = "[]" ] || ng "JSON の tools が [] でない: ${tools}"
  rechecked="$(jq -c '.rechecked' "${d2}/out.json")"
  [ "${rechecked}" = "true" ] || ng "JSON の rechecked が true でない: ${rechecked}"
fi

if [ "${fail}" -ne 0 ]; then
  echo "--- 標準出力（--json なし）"
  sed -n '1,40p' "${d1}/out.txt"
  echo "--- 標準エラー（--json なし）"
  sed -n '1,10p' "${d1}/err.txt"
  echo "--- 標準出力（--json 付き）"
  sed -n '1,60p' "${d2}/out.json"
  exit 1
fi
echo "ok: 終了コード ${code1}/${code2}、最後の行は「${last}」、「違う」と daihon/sakka を含む行なし、JSON は tools=${tools}・rechecked=${rechecked}"
exit 0
