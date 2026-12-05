#!/usr/bin/env bash
# daihon-check: fix-tool-fresh/s2-c1
# def-hash: sha256:5c9832d6b81f8237d9c4880a4749601f505a2794c7c6c378db0dbfac03e362ea
# 見本の台本を写した中に tools/daihon-src を置き、PATH の先頭に偽の daihon（source がルートの中、different）と
# 偽の sakka（source がルートの外、different）を置いて kantoku fix を回す（--json なしと --json 付きを別の写しで）。
# 終了コードが 0 でない・判定の行と次の一手の行・daihon の「違う」の行・sakka の「違う」の行が無い・JSON の merge/rechecked/tools を確かめる。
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
  ( cd "${w}" && git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base ) || return 1
  local real_src
  real_src="$(cd "${w}/tools/daihon-src" && pwd -P)" || return 1
  local a64 b64
  a64="$(printf 'a%.0s' $(seq 1 64))"
  b64="$(printf 'b%.0s' $(seq 1 64))"
  mkdir -p "${dd}/bin" || return 1
  cat > "${dd}/bin/daihon" <<EOF
#!/bin/sh
if [ "\$#" -eq 2 ] && [ "\$1" = "build-info" ] && [ "\$2" = "--json" ]; then
  printf '%s\n' '{"name":"daihon","version":"0.1.0","commit":"abcdef0123456789abcdef0123456789abcdef01","source":"${real_src}","source_hash":"sha256:${a64}","source_hash_now":"sha256:${b64}","source_check":"different"}'
  exit 0
fi
exit 2
EOF
  cat > "${dd}/bin/sakka" <<EOF
#!/bin/sh
if [ "\$#" -eq 2 ] && [ "\$1" = "build-info" ] && [ "\$2" = "--json" ]; then
  printf '%s\n' '{"name":"sakka","version":"0.1.0","commit":"abcdef0123456789abcdef0123456789abcdef01","source":"${dd}/outside","source_hash":"sha256:${a64}","source_hash_now":"sha256:${b64}","source_check":"different"}'
  exit 0
fi
exit 2
EOF
  chmod +x "${dd}/bin/daihon" "${dd}/bin/sakka" || return 1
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

# 1. どちらの終了コードも 0 でない
[ "${code1}" -ne 0 ] || ng "--json なしの終了コードが 0"
[ "${code2}" -ne 0 ] || ng "--json 付きの終了コードが 0"

# 2. 標準出力（--json なし）の最後の空でない行と、その直前の空でない行
grep -v '^[[:space:]]*$' "${d1}/out.txt" > "${d1}/nonempty.txt"
n="$(wc -l < "${d1}/nonempty.txt" | tr -d ' ')"
last="$(tail -n 1 "${d1}/nonempty.txt")"
case "${last}" in
  "判定: merge しない"*) ;;
  *) ng "最後の空でない行が「判定: merge しない」で始まらない: ${last}" ;;
esac
case "${last}" in
  *daihon*) ;;
  *) ng "最後の空でない行に daihon が無い: ${last}" ;;
esac
if [ "${n}" -lt 2 ]; then
  ng "標準出力の空でない行が 2 行に満たない"
else
  prev="$(tail -n 2 "${d1}/nonempty.txt" | sed -n '1p')"
  case "${prev}" in
    *"kantoku fix --scenario session-handoff --yes"*) ;;
    *) ng "直前の空でない行に kantoku fix --scenario session-handoff --yes が無い: ${prev}" ;;
  esac
  # 3. それより前（最後の 2 行より前）の行
  head -n $((n - 2)) "${d1}/nonempty.txt" > "${d1}/before.txt"
  if ! grep 'daihon' "${d1}/before.txt" | grep -q '違う'; then
    ng "判定より前に daihon と「違う」をどちらも含む行が無い"
  fi
  if grep 'sakka' "${d1}/before.txt" | grep -q '違う'; then
    ng "判定より前に sakka と「違う」をどちらも含む行がある: $(grep 'sakka' "${d1}/before.txt" | grep '違う' | head -n 1)"
  fi
fi

# 4. JSON
if ! jq -e . "${d2}/out.json" >/dev/null 2>&1; then
  ng "--json の出力が JSON として読めない"
else
  merge="$(jq -r '.merge' "${d2}/out.json")"
  [ "${merge}" = "blocked" ] || ng "JSON の merge が blocked でない: ${merge}"
  rechecked="$(jq -c '.rechecked' "${d2}/out.json")"
  [ "${rechecked}" = "false" ] || ng "JSON の rechecked が false でない: ${rechecked}"
  dsc="$(jq -c '[.tools[] | select(.name=="daihon") | .source_check]' "${d2}/out.json" 2>&1)"
  [ "${dsc}" = '["different"]' ] || ng "daihon の source_check が [\"different\"] でない: ${dsc}"
  nsakka="$(jq '[.tools[] | select(.name=="sakka")] | length' "${d2}/out.json" 2>&1)"
  [ "${nsakka}" = "0" ] || ng "tools に name が sakka の要素がある（${nsakka} 個）"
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
echo "ok: 終了コード ${code1}/${code2}、最後の行は「${last}」、daihon の「違う」の行あり・sakka の「違う」の行なし、JSON は merge=blocked・rechecked=false・daihon の source_check=different・sakka なし"
exit 0
