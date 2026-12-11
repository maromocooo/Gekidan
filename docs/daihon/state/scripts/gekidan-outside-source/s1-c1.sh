#!/usr/bin/env bash
# daihon-check: gekidan-outside-source/s1-c1
# def-hash: sha256:e8f80f6bfcaba26c569d9e68441ce50efae814eca72b1ef56a5eae601fb71213
# fix-tool-fresh の s2-c1 と同じ準備（見本の写し・tools/daihon-src・準備 H）に、commit の前に gekidan/Cargo.toml を足す。
# 偽の daihon と sakka は source が $D/outside（ルートの外）、偽の gekidan は source が $D/outside/gekidan、source_check が same。
# kantoku fix を --json なしと --json 付きで（別の写しで）回し、gekidan が「比べられない」と出て、判定は見張り直さずに「merge しない」かを確かめる。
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
  local a64 b64
  a64="$(printf 'a%.0s' $(seq 1 64))"
  b64="$(printf 'b%.0s' $(seq 1 64))"
  mkdir -p "${dd}/bin" || return 1
  local name source check
  for name in daihon sakka gekidan; do
    case "${name}" in
      gekidan) source="${outside}/gekidan"; check="same" ;;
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

# 2. 標準出力（--json なし）の最後の空でない行が「判定: merge しない」で始まり、gekidan を含む
nonempty="$(grep -v '^[[:space:]]*$' "${d1}/out.txt")"
last="$(printf '%s\n' "${nonempty}" | tail -n 1)"
before="$(printf '%s\n' "${nonempty}" | sed '$d')"
case "${last}" in
  "判定: merge しない"*) ;;
  *) ng "最後の空でない行が「判定: merge しない」で始まらない: ${last}" ;;
esac
case "${last}" in
  *gekidan*) ;;
  *) ng "最後の空でない行に gekidan が無い: ${last}" ;;
esac

# 3. それより前に gekidan と「比べられない」をどちらも含む行がある
hit="$(printf '%s\n' "${before}" | grep 'gekidan' | grep '比べられない')"
[ -n "${hit}" ] || ng "判定の行より前に gekidan と「比べられない」を含む行が無い"

# 4. gekidan と「同じ」をどちらも含む行が無い
bad="$(grep 'gekidan' "${d1}/out.txt" | grep '同じ')"
[ -z "${bad}" ] || ng "gekidan と「同じ」を含む行がある: ${bad}"

# 5. JSON
want_source="${d2}/outside/gekidan"
if ! jq -e . "${d2}/out.json" >/dev/null 2>&1; then
  ng "--json の出力が JSON として読めない"
else
  merge="$(jq -c '.merge' "${d2}/out.json")"
  [ "${merge}" = '"blocked"' ] || ng "JSON の merge が blocked でない: ${merge}"
  rechecked="$(jq -c '.rechecked' "${d2}/out.json")"
  [ "${rechecked}" = "false" ] || ng "JSON の rechecked が false でない: ${rechecked}"
  tools="$(jq -c '[.tools[] | {name, source_check, source}]' "${d2}/out.json" 2>/dev/null)"
  want="$(jq -nc --arg s "${want_source}" '[{"name":"gekidan","source_check":"unknown","source":$s}]')"
  [ "${tools}" = "${want}" ] || ng "JSON の tools が期待と違う: ${tools}（期待 ${want}）"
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
echo "ok: 終了コード ${code1}/${code2}、最後の行は「${last}」、gekidan は「比べられない」、JSON は merge=${merge}・rechecked=${rechecked}・tools=${tools}"
exit 0
