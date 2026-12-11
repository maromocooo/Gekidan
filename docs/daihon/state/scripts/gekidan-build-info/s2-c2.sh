#!/usr/bin/env bash
# daihon-check: gekidan-build-info/s2-c2
# def-hash: sha256:38326a2ab6618c084294eb18aa0294fc298a2ca8e90cccf29c82f68303617b59
# s2-c1 と同じ準備（見本 v2 の写し + tools/daihon-src、偽の daihon・sakka は source がルートの外）に、
# 準備 H（session-handoff/s1-c1 を除く）を commit の前にする。偽の gekidan はどの引数でも何も出さず終了コード 2。
# (a) $W/gekidan/ を足さない写しで --json 付きと --json なし（別の写し）、(b) $W/gekidan/Cargo.toml を足した写しで --json 付き。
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

# 1 回分の準備: $1 = 一時フォルダ D、$2 = gekidan フォルダの扱い（none = 足さない、cargo = lib.rs と Cargo.toml を足す）
prepare() {
  local dd="$1"
  local mode="$2"
  local w="${dd}/w"
  cp -R "${src}" "${w}" || return 1
  mkdir -p "${w}/tools/daihon-src" || return 1
  echo x > "${w}/tools/daihon-src/lib.rs" || return 1
  if [ "${mode}" = "cargo" ]; then
    mkdir -p "${w}/gekidan" || return 1
    echo x > "${w}/gekidan/lib.rs" || return 1
    printf '%s\n' '[package]' 'name = "gekidan"' > "${w}/gekidan/Cargo.toml" || return 1
  fi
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
  local a64 b64 name
  a64="$(printf 'a%.0s' $(seq 1 64))"
  b64="$(printf 'b%.0s' $(seq 1 64))"
  mkdir -p "${dd}/bin" || return 1
  for name in daihon sakka; do
    cat > "${dd}/bin/${name}" <<EOF
#!/bin/sh
if [ "\$#" -eq 2 ] && [ "\$1" = "build-info" ] && [ "\$2" = "--json" ]; then
  printf '%s\n' '{"name":"${name}","version":"0.1.0","commit":"abcdef0123456789abcdef0123456789abcdef01","source":"${dd}/outside","source_hash":"sha256:${a64}","source_hash_now":"sha256:${b64}","source_check":"different"}'
  exit 0
fi
exit 2
EOF
  done
  cat > "${dd}/bin/gekidan" <<'EOF'
#!/bin/sh
exit 2
EOF
  chmod +x "${dd}/bin/daihon" "${dd}/bin/sakka" "${dd}/bin/gekidan" || return 1
}

run_fix() {
  local dd="$1"
  shift
  ( cd "${dd}/w" && SAMPLE_CLI_FULL=1 PATH="${dd}/bin:${sample}:${PATH}" kantoku fix --scenario session-handoff --yes --no-model --max-retries 1 --worker "cmd:touch fixed.txt" "$@" > "${dd}/out" 2> "${dd}/err.txt" )
}

da="$(mktemp -d)"
dt="$(mktemp -d)"
db="$(mktemp -d)"
trap 'rm -rf "${da}" "${dt}" "${db}"' EXIT

prepare "${da}" none || { echo "NG: (a) --json 付きの準備に失敗"; exit 1; }
prepare "${dt}" none || { echo "NG: (a) --json なしの準備に失敗"; exit 1; }
prepare "${db}" cargo || { echo "NG: (b) の準備に失敗"; exit 1; }

run_fix "${da}" --json
code_a=$?
run_fix "${dt}"
code_t=$?
run_fix "${db}" --json
code_b=$?
echo "kantoku fix の終了コード: (a) --json ${code_a}、(a) --json なし ${code_t}、(b) --json ${code_b}"

# 1. (a) はどれも終了コード 0、(b) は 0 でない
[ "${code_a}" -eq 0 ] || ng "(a) --json 付きの終了コードが 0 でない（${code_a}）"
[ "${code_t}" -eq 0 ] || ng "(a) --json なしの終了コードが 0 でない（${code_t}）"
[ "${code_b}" -ne 0 ] || ng "(b) --json 付きの終了コードが 0"

# 2. (a) の JSON の tools が []
if ! jq -e . "${da}/out" >/dev/null 2>&1; then
  ng "(a) の --json の出力が JSON として読めない"
else
  tools_a="$(jq -c '.tools' "${da}/out")"
  [ "${tools_a}" = '[]' ] || ng "(a) の JSON の tools が [] でない: ${tools_a}"
fi

# 3. (a) の --json なしの標準出力に gekidan を含む行が無い
if grep -q 'gekidan' "${dt}/out"; then
  ng "(a) の --json なしの標準出力に gekidan を含む行がある: $(grep 'gekidan' "${dt}/out" | head -n 1)"
fi

# 4. (b) の JSON の tools
if ! jq -e . "${db}/out" >/dev/null 2>&1; then
  ng "(b) の --json の出力が JSON として読めない"
else
  tools_b="$(jq -c '[.tools[] | {name, source_check}]' "${db}/out" 2>&1)"
  [ "${tools_b}" = '[{"name":"gekidan","source_check":"unknown"}]' ] || ng "(b) の JSON の tools が期待と違う: ${tools_b}"
  merge_b="$(jq -r '.merge' "${db}/out")"
  [ "${merge_b}" = "blocked" ] || ng "(b) の JSON の merge が blocked でない: ${merge_b}"
fi

if [ "${fail}" -ne 0 ]; then
  echo "--- (a) 標準出力（--json なし）"
  sed -n '1,40p' "${dt}/out"
  echo "--- (a) 標準エラー（--json なし）"
  sed -n '1,10p' "${dt}/err.txt"
  echo "--- (a) 標準出力（--json 付き）"
  sed -n '1,60p' "${da}/out"
  echo "--- (b) 標準出力（--json 付き）"
  sed -n '1,60p' "${db}/out"
  exit 1
fi
echo "ok: (a) の終了コードは 0（${code_a}/${code_t}）、(b) は ${code_b}。(a) の tools は []・標準出力に gekidan の行なし、(b) の tools は ${tools_b}・merge は ${merge_b}"
exit 0
