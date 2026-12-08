#!/usr/bin/env bash
# daihon-check: gekidan-outside-source/s1-c2
# def-hash: sha256:36f2d70a36649d9533062cfe9a1d9d374cea6e4327e41d5ba777a2d0f03cbba3
# s1-c1 と同じ準備（見本の写し・tools/daihon-src・準備 H・偽の daihon/sakka/gekidan。source はどれもルートの外）を作る。
# ただし写しに gekidan/ を足さない。kantoku fix を --json なしと --json 付きで（別の写しで）回し、
# gekidan について何も出さず（tools は []）、見張り直して「merge してよい」で終わるかを確かめる。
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

# 1 回分の準備: $1 = 一時フォルダ D。D/w に写しを作り（gekidan/ は足さない）、D/bin に偽の daihon・sakka・gekidan を置く。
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

# 1. どちらの終了コードも 0
[ "${code1}" -eq 0 ] || ng "--json なしの終了コードが 0 でない（${code1}）"
[ "${code2}" -eq 0 ] || ng "--json 付きの終了コードが 0 でない（${code2}）"

# 2. 標準出力（--json なし）の最後の空でない行が「判定: merge してよい」で始まる
last="$(grep -v '^[[:space:]]*$' "${d1}/out.txt" | tail -n 1)"
case "${last}" in
  "判定: merge してよい"*) ;;
  *) ng "最後の空でない行が「判定: merge してよい」で始まらない: ${last}" ;;
esac

# 3. 標準出力（--json なし）に gekidan を含む行が無い
bad="$(grep 'gekidan' "${d1}/out.txt" | head -n 3)"
[ -z "${bad}" ] || ng "標準出力に gekidan を含む行がある: ${bad}"

# 4. JSON の tools が [] で、rechecked が true
if ! jq -e . "${d2}/out.json" >/dev/null 2>&1; then
  ng "--json の出力が JSON として読めない"
  tools=""; rechecked=""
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
echo "ok: 終了コード ${code1}/${code2}、最後の行は「${last}」、gekidan の行なし、JSON は tools=${tools}・rechecked=${rechecked}"
exit 0
