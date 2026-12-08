#!/usr/bin/env bash
# daihon-check: gekidan-outside-source/s2-c1
# def-hash: sha256:bba90d079508f4271e18f3532900298d3cc66cce64a0b45e13fc00dab98670a6
# s1-c1 と同じ準備（見本の写し・tools/daihon-src・gekidan/Cargo.toml・準備 H）を 3 つ作る。
# 偽の daihon と sakka は source が $D/outside（ルートの外）、偽の gekidan は source が写しの $W/gekidan の実体の場所。
# (a) same・--json なし、(b) same・--json 付き、(c) different・--json 付きで kantoku fix を回し、今までどおり比べるかを確かめる。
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

# 1 回分の準備: $1 = 一時フォルダ D、$2 = 偽の gekidan の source_check。
# D/w に写しを作り、D/bin に偽の daihon・sakka・gekidan を置く。
prepare() {
  local dd="$1"
  local gcheck="$2"
  local w="${dd}/w"
  cp -R "${src}" "${w}" || return 1
  mkdir -p "${w}/tools/daihon-src" || return 1
  echo x > "${w}/tools/daihon-src/lib.rs" || return 1
  # commit の前に gekidan/Cargo.toml を足す
  mkdir -p "${w}/gekidan" || return 1
  printf '%s\n' '[package]' 'name = "gekidan"' > "${w}/gekidan/Cargo.toml" || return 1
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
  local gsrc
  gsrc="$(cd "${w}/gekidan" && pwd -P)" || return 1
  local a64 b64
  a64="$(printf 'a%.0s' $(seq 1 64))"
  b64="$(printf 'b%.0s' $(seq 1 64))"
  mkdir -p "${dd}/bin" || return 1
  local name source check
  for name in daihon sakka gekidan; do
    case "${name}" in
      gekidan) source="${gsrc}"; check="${gcheck}" ;;
      *) source="${outside}"; check="different" ;;
    esac
    cat > "${dd}/bin/${name}" <<EOF
#!/bin/sh
if [ "\$#" -eq 2 ] && [ "\$1" = "build-info" ] && [ "\$2" = "--json" ]; then
  printf '%s\n' '{"name":"${name}","version":"0.1.0","commit":"abcdef0123456789abcdef0123456789abcdef01","source":"${source}","source_hash":"sha256:${a64}","source_hash_now":"sha256:${b64}","source_check":"${check}"}'
  exit 0
fi
exit 2
EOF
    chmod +x "${dd}/bin/${name}" || return 1
  done
}

da="$(mktemp -d)"
db="$(mktemp -d)"
dc="$(mktemp -d)"
trap 'rm -rf "${da}" "${db}" "${dc}"' EXIT

prepare "${da}" same || { echo "NG: (a) の準備に失敗"; exit 1; }
prepare "${db}" same || { echo "NG: (b) の準備に失敗"; exit 1; }
prepare "${dc}" different || { echo "NG: (c) の準備に失敗"; exit 1; }

( cd "${da}/w" && SAMPLE_CLI_FULL=1 PATH="${da}/bin:${sample}:${PATH}" kantoku fix --scenario session-handoff --yes --no-model --max-retries 1 --worker "cmd:touch fixed.txt" > "${da}/out.txt" 2> "${da}/err.txt" )
codea=$?
( cd "${db}/w" && SAMPLE_CLI_FULL=1 PATH="${db}/bin:${sample}:${PATH}" kantoku fix --scenario session-handoff --yes --no-model --max-retries 1 --worker "cmd:touch fixed.txt" --json > "${db}/out.json" 2> "${db}/err.txt" )
codeb=$?
( cd "${dc}/w" && SAMPLE_CLI_FULL=1 PATH="${dc}/bin:${sample}:${PATH}" kantoku fix --scenario session-handoff --yes --no-model --max-retries 1 --worker "cmd:touch fixed.txt" --json > "${dc}/out.json" 2> "${dc}/err.txt" )
codec=$?
echo "kantoku fix の終了コード: (a) ${codea}、(b) ${codeb}、(c) ${codec}"

# 1. (a) と (b) は終了コード 0
[ "${codea}" -eq 0 ] || ng "(a) の終了コードが 0 でない（${codea}）"
[ "${codeb}" -eq 0 ] || ng "(b) の終了コードが 0 でない（${codeb}）"

# 2. (a) の標準出力の最後の空でない行が「判定: merge してよい」で始まる
nonempty="$(grep -v '^[[:space:]]*$' "${da}/out.txt")"
last="$(printf '%s\n' "${nonempty}" | tail -n 1)"
before="$(printf '%s\n' "${nonempty}" | sed '$d')"
case "${last}" in
  "判定: merge してよい"*) ;;
  *) ng "(a) の最後の空でない行が「判定: merge してよい」で始まらない: ${last}" ;;
esac

# 3. それより前に gekidan と「同じ」と abcdef0 をどれも含む行がある
hit="$(printf '%s\n' "${before}" | grep 'gekidan' | grep '同じ' | grep 'abcdef0')"
[ -n "${hit}" ] || ng "(a) の判定の行より前に gekidan と「同じ」と abcdef0 をどれも含む行が無い"

# 4. gekidan と「比べられない」をどちらも含む行が無い
bad="$(grep 'gekidan' "${da}/out.txt" | grep '比べられない')"
[ -z "${bad}" ] || ng "(a) に gekidan と「比べられない」を含む行がある: ${bad}"

# 5. (b) の JSON
if ! jq -e . "${db}/out.json" >/dev/null 2>&1; then
  ng "(b) の出力が JSON として読めない"
else
  toolsb="$(jq -c '[.tools[] | {name, source_check}]' "${db}/out.json" 2>&1)"
  [ "${toolsb}" = '[{"name":"gekidan","source_check":"same"}]' ] || ng "(b) の tools が期待と違う: ${toolsb}"
fi

# 6. (c) は終了コードが 0 でなく、JSON の merge が blocked、rechecked が false、gekidan の source_check が different
[ "${codec}" -ne 0 ] || ng "(c) の終了コードが 0"
if ! jq -e . "${dc}/out.json" >/dev/null 2>&1; then
  ng "(c) の出力が JSON として読めない"
else
  mergec="$(jq -r '.merge' "${dc}/out.json")"
  [ "${mergec}" = "blocked" ] || ng "(c) の merge が blocked でない: ${mergec}"
  recheckedc="$(jq -c '.rechecked' "${dc}/out.json")"
  [ "${recheckedc}" = "false" ] || ng "(c) の rechecked が false でない: ${recheckedc}"
  gscc="$(jq -c '[.tools[] | select(.name=="gekidan") | .source_check]' "${dc}/out.json" 2>&1)"
  [ "${gscc}" = '["different"]' ] || ng "(c) の gekidan の source_check が [\"different\"] でない: ${gscc}"
fi

if [ "${fail}" -ne 0 ]; then
  echo "--- (a) 標準出力"
  sed -n '1,40p' "${da}/out.txt"
  echo "--- (a) 標準エラー"
  sed -n '1,10p' "${da}/err.txt"
  echo "--- (b) 標準出力"
  sed -n '1,60p' "${db}/out.json"
  echo "--- (c) 標準出力"
  sed -n '1,60p' "${dc}/out.json"
  exit 1
fi
echo "ok: 終了コード ${codea}/${codeb}/${codec}、(a) の最後の行は「${last}」、gekidan の「同じ」の行あり、(b) tools=${toolsb}、(c) merge=${mergec}・rechecked=${recheckedc}・gekidan=${gscc}"
exit 0
