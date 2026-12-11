#!/usr/bin/env bash
# daihon-check: worker-confine-project/s3-c2
# def-hash: sha256:db13e8ffa6fe06e03aa73ffa964236a1ae69b737fda75fd5652ed6335cd3af07
# files+shell で、作った設定を読み直して通ったので起こす。起こす前の確かめを崩すテストがある。
set -u

if [ "$(uname -s)" != Darwin ]; then
  if ! command -v bwrap >/dev/null 2>&1 || ! command -v socat >/dev/null 2>&1; then
    echo "skip: macOS でなく、bwrap か socat が PATH に無い" >&2
    exit 77
  fi
fi
if ! command -v jq >/dev/null 2>&1; then
  echo "skip: jq が無い" >&2
  exit 77
fi
if ! command -v cargo >/dev/null 2>&1 && [ ! -x "${HOME}/.cargo/bin/cargo" ]; then
  echo "skip: cargo が無い" >&2
  exit 77
fi

mkdir -p .tmp
ROOT="$(pwd)"
T="$(mktemp -d "${ROOT}/.tmp/try-wcp.XXXXXX")" || { echo "NG: 一時フォルダを作れない"; exit 1; }
trap 'rm -rf "${T}"' EXIT
export KANTOKU_STATE_DIR="${T}/s" KANTOKU_DB_PATH="${T}/k.db" KANTOKU_STRONG_MODEL=none
export PATH="${T}/bin:${ROOT}/Daihon/examples/sample-project:${ROOT}/.tools/bin:${PATH}:${HOME}/.cargo/bin"

# 偽の claude: --version のほかは標準入力を読み捨てて 0 で終わる
mkdir -p "${T}/bin"
cat > "${T}/bin/claude" <<'EOF'
#!/bin/sh
if [ "$1" = "--version" ]; then echo "0.0.0 (fake)"; exit 0; fi
cat > /dev/null
exit 0
EOF
chmod +x "${T}/bin/claude"

cp -R Daihon/examples/v2 "${T}/w-V"
printf '\n[confine]\nmode = "files+shell"\n' >> "${T}/w-V/.daihon.toml"
(
  cd "${T}/w-V" || exit 1
  git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base
  kantoku fix --scenario session-handoff --yes --no-model --max-retries 1 --worker claude --json < /dev/null > "${T}/out-V.json" 2> "${T}/err-V.txt"
)

fail=0
ng() { echo "NG: $*"; fail=1; }
snip() { head -c 300 "$1" 2>/dev/null | tr '\n' ' '; }

applied="$(jq -r '.confine.applied // empty' "${T}/out-V.json" 2>/dev/null)"
if [ "${applied}" != "files+shell" ]; then
  ng "out-V.json の .confine.applied が files+shell でない（${applied}）。stderr: $(snip "${T}/err-V.txt")"
fi

# cargo test
( cd Kantoku && cargo test --locked -p kantoku-core confine ) > "${T}/test.txt" 2>&1
code=$?
grep -E 'test result:' "${T}/test.txt" > "${T}/results.txt"
if [ "${code}" -ne 0 ]; then
  ng "cargo test --locked -p kantoku-core confine の終了コードが 0 でない（${code}）: $(tr '\n' ' ' < "${T}/results.txt" | head -c 300)"
fi
if ! grep -E 'test result: ok\. [0-9]+ passed' "${T}/results.txt" | awk '{ for (i = 1; i < NF; i++) if ($(i+1) ~ /^passed/ && $i + 0 >= 1) f = 1 } END { exit f ? 0 : 1 }'; then
  ng "cargo test の出力に、1 以上の passed を持つ test result: ok の行が無い"
fi

# kantoku-core の中の、名前に confine を含む #[test] 関数の本体を取り出す
: > "${T}/bodies.txt"
find Kantoku/crates/kantoku-core -name '*.rs' -type f | while IFS= read -r f; do
  awk -v F="${f}" '
    function strip(s) { gsub(/"([^"\\]|\\.)*"/, "\"\"", s); gsub(/\/\/.*$/, "", s); return s }
    /^[[:space:]]*#\[test\]/ { pend = 1; next }
    pend && !inb && /fn[[:space:]]+[A-Za-z0-9_]+/ {
      name = $0; sub(/.*fn[[:space:]]+/, "", name); sub(/[^A-Za-z0-9_].*/, "", name)
      pend = 0
      if (name ~ /confine/) { inb = 1; depth = 0; started = 0; print "=== " F " " name }
    }
    inb {
      print
      s = strip($0)
      o = gsub(/\{/, "{", s); c = gsub(/\}/, "}", s)
      depth += o - c
      if (o > 0) started = 1
      if (started && depth <= 0) { inb = 0; print "=== end" }
    }
  ' "${f}" >> "${T}/bodies.txt"
done

if ! grep -q '^=== .* .*confine' "${T}/bodies.txt"; then
  ng "Kantoku/crates/kantoku-core に、名前に confine を含む #[test] の関数が無い"
else
  # 関数ごとに、r3 のキーを崩す行と、断られる（Err）ことを見る assert があるか
  found="$(awk '
    /^=== end$/ { if (inb && key && mut && (rej || (rejcall && hasassert))) ok = ok " " name; inb = 0; next }
    /^=== / { inb = 1; name = $NF; key = 0; mut = 0; rej = 0; rejcall = 0; hasassert = 0; next }
    inb {
      if ($0 ~ /(enabled|failIfUnavailable|allowUnsandboxedCommands|denyRead|allowRead|allowWrite|allowedDomains|strictAllowlist|GIT_CONFIG_GLOBAL|GIT_CONFIG_COUNT|GIT_CONFIG_KEY_0|GIT_CONFIG_VALUE_0|excludesFile)/) key = 1
      if ($0 ~ /(remove\(|\][[:space:]]*=[^=]|insert\()/) mut = 1
      if ($0 ~ /assert/ && $0 ~ /(is_err|\.err\(\)|unwrap_err|Err\()/) rej = 1
      if ($0 ~ /\.err\(\)|is_err|unwrap_err/) rejcall = 1
      if ($0 ~ /assert/) hasassert = 1
    }
    END { print ok }
  ' "${T}/bodies.txt")"
  if [ -z "${found}" ]; then
    ng "名前に confine を含む #[test] の関数に、r3 のキーを外すか値を変えた設定を確かめに渡して断られることを見る assert が無い"
  fi
fi

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
echo "ok: applied=files+shell、cargo test ok（$(tr '\n' ' ' < "${T}/results.txt" | head -c 200)）、テスト:${found}"
exit 0
