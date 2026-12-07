#!/usr/bin/env bash
# daihon-check: gekidan-build-info/s2-c1
# def-hash: sha256:8438984ef98665ebb48e706ebbc9e3c07f97829cb566dca678d05ebddba47a17
# fix-tool-fresh の s2-c1 と同じ準備（見本 v2 の写し + tools/daihon-src）に、commit の前に gekidan/lib.rs を足す。
# 偽の daihon・sakka は source がルートの外（different）、偽の gekidan は source が $W/gekidan の実体（different）。
# kantoku fix を --json なしと --json 付きで（別の写しで）回し、終了コード・最後の行・gekidan の「違う」の行・JSON を確かめる。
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

# 1 回分の準備: $1 = 一時フォルダ D。D/w に写しを作り、D/bin に偽の daihon・sakka・gekidan を置く。
prepare() {
  local dd="$1"
  local w="${dd}/w"
  cp -R "${src}" "${w}" || return 1
  mkdir -p "${w}/tools/daihon-src" "${w}/gekidan" || return 1
  echo x > "${w}/tools/daihon-src/lib.rs" || return 1
  echo x > "${w}/gekidan/lib.rs" || return 1
  ( cd "${w}" && git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base ) || return 1
  local real_g
  real_g="$(cd "${w}/gekidan" && pwd -P)" || return 1
  local a64 b64 commit
  a64="$(printf 'a%.0s' $(seq 1 64))"
  b64="$(printf 'b%.0s' $(seq 1 64))"
  commit="abcdef0123456789abcdef0123456789abcdef01"
  mkdir -p "${dd}/bin" || return 1
  local name srcpath
  for name in daihon sakka gekidan; do
    if [ "${name}" = "gekidan" ]; then srcpath="${real_g}"; else srcpath="${dd}/outside"; fi
    cat > "${dd}/bin/${name}" <<EOF
#!/bin/sh
if [ "\$#" -eq 2 ] && [ "\$1" = "build-info" ] && [ "\$2" = "--json" ]; then
  printf '%s\n' '{"name":"${name}","version":"0.1.0","commit":"${commit}","source":"${srcpath}","source_hash":"sha256:${a64}","source_hash_now":"sha256:${b64}","source_check":"different"}'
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

prepare "${d1}" || { echo "NG: 1 回目の準備に失敗"; exit 1; }
prepare "${d2}" || { echo "NG: 2 回目の準備に失敗"; exit 1; }

( cd "${d1}/w" && SAMPLE_CLI_FULL=1 PATH="${d1}/bin:${sample}:${PATH}" kantoku fix --scenario session-handoff --yes --no-model --max-retries 1 --worker "cmd:touch fixed.txt" > "${d1}/out.txt" 2> "${d1}/err.txt" )
code1=$?
( cd "${d2}/w" && SAMPLE_CLI_FULL=1 PATH="${d2}/bin:${sample}:${PATH}" kantoku fix --scenario session-handoff --yes --no-model --max-retries 1 --worker "cmd:touch fixed.txt" --json > "${d2}/out.json" 2> "${d2}/err.txt" )
code2=$?
echo "kantoku fix の終了コード: --json なし ${code1}、--json 付き ${code2}"

# 1. どちらの終了コードも 0 でない
[ "${code1}" -ne 0 ] || ng "--json なしの終了コードが 0"
[ "${code2}" -ne 0 ] || ng "--json 付きの終了コードが 0"

# 2. 標準出力（--json なし）の最後の空でない行
grep -v '^[[:space:]]*$' "${d1}/out.txt" > "${d1}/nonempty.txt"
n="$(wc -l < "${d1}/nonempty.txt" | tr -d ' ')"
last="$(tail -n 1 "${d1}/nonempty.txt")"
case "${last}" in
  "判定: merge しない"*) ;;
  *) ng "最後の空でない行が「判定: merge しない」で始まらない: ${last}" ;;
esac
case "${last}" in
  *gekidan*) ;;
  *) ng "最後の空でない行に gekidan が無い: ${last}" ;;
esac

# 3. それより前（最後の空でない行より前）に gekidan と「違う」をどちらも含む行
if [ "${n}" -lt 2 ]; then
  ng "最後の空でない行より前に行が無い（gekidan と「違う」の行が無い）"
else
  head -n $((n - 1)) "${d1}/nonempty.txt" > "${d1}/before.txt"
  if ! grep 'gekidan' "${d1}/before.txt" | grep -q '違う'; then
    ng "判定より前に gekidan と「違う」をどちらも含む行が無い"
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
  gsc="$(jq -c '[.tools[] | select(.name=="gekidan") | .source_check]' "${d2}/out.json" 2>&1)"
  [ "${gsc}" = '["different"]' ] || ng "gekidan の source_check が [\"different\"] でない: ${gsc}"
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
echo "ok: 終了コード ${code1}/${code2}、最後の行は「${last}」、gekidan の「違う」の行あり、JSON は merge=blocked・rechecked=false・gekidan の source_check=different"
exit 0
