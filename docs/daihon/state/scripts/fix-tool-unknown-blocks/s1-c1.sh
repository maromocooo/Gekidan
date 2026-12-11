#!/usr/bin/env bash
# daihon-check: fix-tool-unknown-blocks/s1-c1
# def-hash: sha256:2f2e355c25135b7cb24127de744f21f1800c10dd7523f8bbfd25666babfcfa9c
# fix-tool-fresh の s2-c1 と同じ準備（見本の写し・tools/daihon-src）に準備 H（session-handoff/s1-c1 を除く）を足し、
# 偽の daihon（source がルートの中、unknown、source_hash_now が null）と偽の sakka（source がルートの外）を置いて
# kantoku fix を回す（--json なしと --json 付きを別の写しで）。比べられない道具があれば merge しないと出るかを確かめる。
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
  local real_src
  real_src="$(cd "${w}/tools/daihon-src" && pwd -P)" || return 1
  local a64 b64
  a64="$(printf 'a%.0s' $(seq 1 64))"
  b64="$(printf 'b%.0s' $(seq 1 64))"
  mkdir -p "${dd}/bin" || return 1
  cat > "${dd}/bin/daihon" <<EOF
#!/bin/sh
if [ "\$#" -eq 2 ] && [ "\$1" = "build-info" ] && [ "\$2" = "--json" ]; then
  printf '%s\n' '{"name":"daihon","version":"0.1.0","commit":"abcdef0123456789abcdef0123456789abcdef01","source":"${real_src}","source_hash":"sha256:${a64}","source_hash_now":null,"source_check":"unknown"}'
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
  # 3. それより前（最後の 2 行より前）に daihon と「比べられない」をどちらも含む行がある
  head -n $((n - 2)) "${d1}/nonempty.txt" > "${d1}/before.txt"
  if ! grep 'daihon' "${d1}/before.txt" | grep -q '比べられない'; then
    ng "判定より前に daihon と「比べられない」をどちらも含む行が無い"
  fi
fi

# 4. 「台本全体をモデルなしで見張り直します」を含む行が標準出力にも標準エラーにも無い
for f in "${d1}/out.txt" "${d1}/err.txt" "${d2}/out.json" "${d2}/err.txt"; do
  if grep -qF '台本全体をモデルなしで見張り直します' "${f}"; then
    ng "「台本全体をモデルなしで見張り直します」を含む行がある（$(basename "$(dirname "${f}")")/$(basename "${f}")）"
  fi
done

# 5. JSON
if ! jq -e . "${d2}/out.json" >/dev/null 2>&1; then
  ng "--json の出力が JSON として読めない"
else
  merge="$(jq -r '.merge' "${d2}/out.json")"
  [ "${merge}" = "blocked" ] || ng "JSON の merge が blocked でない: ${merge}"
  rechecked="$(jq -c '.rechecked' "${d2}/out.json")"
  [ "${rechecked}" = "false" ] || ng "JSON の rechecked が false でない: ${rechecked}"
  tools="$(jq -c '[.tools[] | {name, source_check}]' "${d2}/out.json" 2>&1)"
  [ "${tools}" = '[{"name":"daihon","source_check":"unknown"}]' ] || ng "JSON の tools が期待と違う: ${tools}"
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
echo "ok: 終了コード ${code1}/${code2}、最後の行は「${last}」、daihon の「比べられない」の行あり、見張り直しなし、JSON は merge=blocked・rechecked=false・tools=${tools}"
exit 0
