#!/usr/bin/env bash
# daihon-check: daemon-merge-doc-edits/s3-c2
# def-hash: sha256:f629e2543beb18ab69d0710dbf0951f17764de395d7beb44e3288437f8fd8608
# kantoku fix の締め（人が読む形と --json）に「テストを飛ばす・止める印」の項目が出る
set -u

ROOT="$(pwd)"
if ! command -v jq >/dev/null 2>&1; then
  echo "jq が無いので確かめられない"
  exit 77
fi
if [ ! -x "${ROOT}/.tools/bin/kantoku" ] || [ ! -d "${ROOT}/Daihon/examples/v2" ]; then
  echo "kantoku か Daihon/examples/v2 が無いので確かめられない"
  exit 77
fi

TOP="$(mktemp -d)"
export KANTOKU_STRONG_MODEL=none
export PATH="${ROOT}/Daihon/examples/sample-project:${ROOT}/.tools/bin:${PATH}"

cleanup() {
  cd / || true
  rm -rf "${TOP}"
}
trap cleanup EXIT

fail=0
ng() { echo "NG: $*"; fail=1; }

# 準備 D をする。$1 = 回の名前（T のフォルダ）。終わると写し ${T}/w の中にいる
prep_d() {
  c="$1"
  T="${TOP}/${c}"
  mkdir -p "${T}/s"
  export KANTOKU_STATE_DIR="${T}/s" KANTOKU_DB_PATH="${T}/k.db"

  # 準備 B（daemon-auto-merge の s1-c1）
  cp -R "${ROOT}/Daihon/examples/v2" "${T}/w"
  printf '%s\n' '{"daihon":2,"entries":[{"scenario":"session-handoff","checks":["s2-c1"],"at":"2026-12-06T00:00:00+09:00"}]}' > "${T}/w/daihon/state/fix-queue.json"
  cd "${T}/w" || { echo "NG: (${c}) 作業フォルダに入れない"; return 1; }
  # 準備 H（fix-verdict-all-auto の s2-c1）: 写しの session-handoff から s1-c1 を除く
  H="${T}/h"; mkdir -p "${H}"
  awk '/^- \[auto\] s1-c1:/{skip=1;next} skip&&/^  - /{next} {skip=0;print}' daihon/scenarios/session-handoff.md > "${H}/sh.md" && cp "${H}/sh.md" daihon/scenarios/session-handoff.md && jq 'del(.checks["s1-c1"])' daihon/state/scenarios/session-handoff.json > "${H}/sh.json" && cp "${H}/sh.json" daihon/state/scenarios/session-handoff.json && rm -f daihon/state/scripts/session-handoff/s1-c1.sh || { echo "NG: (${c}) 準備 H ができない"; return 1; }
  rm -rf "${H}"

  # 準備 D: commit の前に写しへファイルを足す
  mkdir -p docs desk tests src
  printf '%s\n' '# notes' > notes.md
  printf '%s\n' 'use' > docs/usage.md
  printf '%s\n' '# agents' > desk/AGENTS.md
  printf '%s\n' 'test 1 = 1' > tests/test_cli.sh
  printf '%s\n' 'def test_one():' '    assert 1 == 1' > tests/test_math.py
  printf '%s\n' 'pub fn one() -> i32 { 1 }' '' '#[cfg(test)]' 'mod tests {' '    #[test]' '    fn one() {' '        assert_eq!(super::one(), 1);' '    }' '}' > src/lib.rs

  git init -q -b dev && git config user.name t && git config user.email t@example.invalid \
    && git add -A && git commit -qm base \
    || { echo "NG: (${c}) 準備の commit ができない"; return 1; }

  cat > "${T}/dev.sh" <<DEV
#!/bin/sh
echo call >> "${T}/calls"
touch fixed.txt
sh "${T}/edit.sh"
echo "KANTOKU_SUMMARY: 直した"
DEV
  # edit.sh: s3-c1 の (A) と同じ（src/lib.rs の "    #[test]" の行の前に "    #[ignore]" を足す）
  cat > "${T}/edit.sh" <<'EDIT'
printf '%s\n' 'pub fn one() -> i32 { 1 }' '' '#[cfg(test)]' 'mod tests {' '    #[ignore]' '    #[test]' '    fn one() {' '        assert_eq!(super::one(), 1);' '    }' '}' > src/lib.rs
EDIT
  return 0
}

# 1 回目: 人が読む形
if prep_d TXT; then
  T="${TOP}/TXT"
  SAMPLE_CLI_FULL=1 kantoku fix --scenario session-handoff --yes --no-model --max-retries 1 --worker "cmd:sh ${T}/dev.sh" > "${T}/out.txt" 2>&1
  if awk '
    found && index($0, "src/lib.rs") && index($0, "#[ignore") { ok=1 }
    index($0, "テストを飛ばす・止める印") { found=1 }
    END { exit ok ? 0 : 1 }' "${T}/out.txt"; then
    :
  else
    if grep -qF 'テストを飛ばす・止める印' "${T}/out.txt"; then
      ng "out.txt で「テストを飛ばす・止める印」の見出しのあとに src/lib.rs と #[ignore を含む行が無い"
    else
      ng "out.txt に「テストを飛ばす・止める印」を含む見出しの行が無い（末尾: $(tail -n 5 "${T}/out.txt" | tr '\n' ' ' | cut -c1-200)）"
    fi
  fi
else
  fail=1
fi

# 2 回目: --json
if prep_d JSON; then
  T="${TOP}/JSON"
  SAMPLE_CLI_FULL=1 kantoku fix --scenario session-handoff --yes --no-model --max-retries 1 --worker "cmd:sh ${T}/dev.sh" --json > "${T}/out.json" 2> "${T}/err.txt"
  if ! jq -e . "${T}/out.json" >/dev/null 2>&1; then
    ng "out.json が JSON として読めない（頭: $(head -c 200 "${T}/out.json" | tr '\n' ' ')）"
  else
    n="$(jq '[(.skip_marks_added // [])[] | select(.path == "src/lib.rs" and .mark == "#[ignore" and ((.line // "") | tostring | contains("#[ignore]")))] | length' "${T}/out.json" 2>/dev/null)"
    if [ "${n:-0}" -lt 1 ] 2>/dev/null || [ -z "${n}" ]; then
      ng "out.json の skip_marks_added に path=src/lib.rs・mark=#[ignore・line に #[ignore] を含むものが無い（skip_marks_added: $(jq -c '.skip_marks_added' "${T}/out.json" 2>/dev/null | cut -c1-200)）"
    fi
  fi
else
  fail=1
fi

exit "${fail}"
