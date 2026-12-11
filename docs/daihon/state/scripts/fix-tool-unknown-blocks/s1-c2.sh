#!/usr/bin/env bash
# daihon-check: fix-tool-unknown-blocks/s1-c2
# def-hash: sha256:f39c01a91f0f970d4a8c8d2bd4614fec097b30dbd8ac2b7fd00a9bafbcbb51a2
# gekidan-outside-source の s1-c1 と同じ準備（見本の写し・tools/daihon-src・準備 H・gekidan/Cargo.toml、
# 偽の daihon と sakka は source がルートの外、偽の gekidan は source が $D/outside/gekidan で same）を作り、
# kantoku fix を --json 付きと --json なしで（別の写しで）回す。gekidan を比べられないので merge しないと出るかを確かめる。
set -u

export PATH="${HOME}/Gekidan/.tools/bin:${HOME}/.cargo/bin:${PATH}"

root="$(pwd)"
src="${root}/Daihon/examples/v2"
sample="${root}/Daihon/examples/sample-project"
for c in kantoku git jq awk; do
  command -v "${c}" >/dev/null 2>&1 || { echo "${c} が見つからない" >&2; exit 77; }
done
[ -d "${src}" ] || { echo "Daihon/examples/v2 が見つからない" >&2; exit 77; }
[ -x "${sample}/sample-cli" ] || { echo "Daihon/examples/sample-project/sample-cli が見つからない" >&2; exit 77; }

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

# 1 回目: --json 付き
prepare "${d1}" || { echo "NG: 1 回目の準備に失敗"; exit 1; }
( cd "${d1}/w" && SAMPLE_CLI_FULL=1 PATH="${d1}/bin:${sample}:${PATH}" kantoku fix --scenario session-handoff --yes --no-model --max-retries 1 --worker "cmd:touch fixed.txt" --json > "${d1}/out.json" 2> "${d1}/err.txt" )
code_json=$?
# 2 回目: 別の写しで --json なし
prepare "${d2}" || { echo "NG: 2 回目の準備に失敗"; exit 1; }
( cd "${d2}/w" && SAMPLE_CLI_FULL=1 PATH="${d2}/bin:${sample}:${PATH}" kantoku fix --scenario session-handoff --yes --no-model --max-retries 1 --worker "cmd:touch fixed.txt" > "${d2}/out.txt" 2> "${d2}/err.txt" )
code_txt=$?
echo "kantoku fix の終了コード: --json 付き ${code_json}、--json なし ${code_txt}"

# 1. どちらの終了コードも 0 でない
[ "${code_json}" -ne 0 ] || ng "--json 付きの終了コードが 0"
[ "${code_txt}" -ne 0 ] || ng "--json なしの終了コードが 0"

# 2. out.txt の最後の空でない行が「判定: merge しない」で始まって gekidan を含む
last="$(grep -v '^[[:space:]]*$' "${d2}/out.txt" | tail -n 1)"
case "${last}" in
  "判定: merge しない"*) ;;
  *) ng "out.txt の最後の空でない行が「判定: merge しない」で始まらない: ${last}" ;;
esac
case "${last}" in
  *gekidan*) ;;
  *) ng "out.txt の最後の空でない行に gekidan が無い: ${last}" ;;
esac

# 3. out.json の merge・rechecked・tools
merge="" rechecked="" tools=""
if ! jq -e . "${d1}/out.json" >/dev/null 2>&1; then
  ng "out.json が JSON として読めない"
else
  merge="$(jq -c '.merge' "${d1}/out.json")"
  [ "${merge}" = '"blocked"' ] || ng "out.json の merge が blocked でない: ${merge}"
  rechecked="$(jq -c '.rechecked' "${d1}/out.json")"
  [ "${rechecked}" = "false" ] || ng "out.json の rechecked が false でない: ${rechecked}"
  tools="$(jq -c '[.tools[] | {name, source_check}]' "${d1}/out.json" 2>/dev/null)"
  want='[{"name":"gekidan","source_check":"unknown"}]'
  [ "${tools}" = "${want}" ] || ng "out.json の tools が期待と違う: ${tools}（期待 ${want}）"
fi

if [ "${fail}" -ne 0 ]; then
  echo "--- out.json"
  sed -n '1,60p' "${d1}/out.json"
  echo "--- 標準エラー（--json 付き）"
  sed -n '1,10p' "${d1}/err.txt"
  echo "--- out.txt"
  sed -n '1,40p' "${d2}/out.txt"
  echo "--- 標準エラー（--json なし）"
  sed -n '1,10p' "${d2}/err.txt"
  exit 1
fi
echo "ok: 終了コード ${code_json}/${code_txt}、最後の行は「${last}」、JSON は merge=${merge}・rechecked=${rechecked}・tools=${tools}"
exit 0
