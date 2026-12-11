#!/usr/bin/env bash
# daihon-check: daemon-merge-doc-edits/s4-c1
# def-hash: sha256:d6f5de672aa36cf4e239a048e22439e269d0dbde94615761359605c9c91fe9f8
# 開発役が途中で commit した（git の動き）直しは、文書だけでも今までどおり判断待ち。commit しなければ聞かずに dev に入る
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
  for c in A B; do
    if [ -d "${TOP}/${c}/s" ]; then
      KANTOKU_STATE_DIR="${TOP}/${c}/s" KANTOKU_DB_PATH="${TOP}/${c}/k.db" kantoku daemon stop >/dev/null 2>&1 || true
    fi
  done
  cd / || true
  rm -rf "${TOP}"
}
trap cleanup EXIT

fail=0
ng() { echo "NG: $*"; fail=1; }

# 準備 D をして流れ R をする。
# $1 = 回の名前、$2 は使わない（0 を渡す）、
# $3 = edit.sh の中身、$4 = dec なら decisions の長さが 1 になるまで待つ（それ以外は last.outcome が空でなくなるまで）
run_case() {
  c="$1"; cfg="$2"; edit="$3"; wait_mode="$4"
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
    && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base \
    || { echo "NG: (${c}) 準備の commit ができない"; return 1; }

  cat > "${T}/dev.sh" <<DEV
#!/bin/sh
echo call >> "${T}/calls"
touch fixed.txt
sh "${T}/edit.sh"
echo "KANTOKU_SUMMARY: 直した"
DEV
  printf '%s\n' "${edit}" > "${T}/edit.sh"
  printf '%s\n' '{"runs_per_day":5,"run_time":"40s","poll":"1s"}' > "${T}/s/auto-fix.json"

  # 流れ R
  kantoku auto-fix --enable --worker "cmd:sh ${T}/dev.sh" --max-retries 1 >"${T}/enable.out" 2>&1
  code=$?
  if [ "${code}" != "0" ]; then
    echo "NG: (${c}) kantoku auto-fix --enable が exit=${code} で終わった: $(tail -n 3 "${T}/enable.out" | tr '\n' ' ')"
    return 1
  fi
  if ! SAMPLE_CLI_FULL=1 kantoku daemon start >"${T}/start.out" 2>&1; then
    echo "NG: (${c}) kantoku daemon start が失敗した: $(tail -n 3 "${T}/start.out" | tr '\n' ' ')"
    return 1
  fi
  i=0
  while [ "${i}" -lt 60 ]; do
    if [ "${wait_mode}" = "dec" ]; then
      # decisions の長さが 1 になるまで待つ。回が判断待ち以外で終わったら（last.outcome が decision 以外で出たら）、もう判断待ちは出ないので待つのをやめる
      sj="$(kantoku daemon status --json 2>/dev/null)"
      n="$(printf '%s' "${sj}" | jq -r '(.auto_fix.repos[0].decisions // []) | length' 2>/dev/null)"
      [ "${n}" = "1" ] && break
      o="$(printf '%s' "${sj}" | jq -r '.auto_fix.repos[0].last.outcome // empty' 2>/dev/null)"
      [ -n "${o}" ] && [ "${o}" != "decision" ] && break
    else
      o="$(kantoku daemon status --json 2>/dev/null | jq -r '.auto_fix.repos[0].last.outcome // empty' 2>/dev/null)"
      [ -n "${o}" ] && break
    fi
    sleep 1
    i=$((i + 1))
  done
  sleep 3
  kantoku daemon status --json > "${T}/st.json" 2>/dev/null
  kantoku daemon status > "${T}/st.txt" 2>/dev/null
  kantoku daemon stop >/dev/null 2>&1
  return 0
}

# いまの回の last.outcome が $2 であるか
check_outcome() {
  c="$1"; want="$2"
  l_out="$(jq -r '.auto_fix.repos[0].last.outcome // empty' "${T}/st.json" 2>/dev/null)"
  [ "${l_out}" = "${want}" ] || ng "(${c}) last.outcome が ${want} でない（${l_out:-なし}）"
}

# (A) 開発役が途中で commit し HEAD が動いた直しは、文書だけでも判断待ち
if run_case A 0 'echo more >> notes.md; git add -A; git commit -qm wip' dec; then
  T="${TOP}/A"
  check_outcome A decision
  nl="$(git log --oneline dev 2>/dev/null | wc -l | tr -d ' ')"
  [ "${nl}" = "1" ] || ng "(A) git log --oneline dev が 1 行でない（${nl} 行）"
  F="$(jq -r '.auto_fix.repos[0].decisions[0].finding // empty' "${T}/st.json" 2>/dev/null)"
  if [ -z "${F}" ]; then
    ng "(A) decisions[0].finding が無い"
  else
    ff="daihon/state/findings/${F}.json"
    if [ ! -f "${ff}" ]; then
      ng "(A) ${ff} が無い"
    else
      txt="$(jq -r '(.summary // "") + " " + (.detail // "")' "${ff}" 2>/dev/null)"
      printf '%s' "${txt}" | grep -qF -- 'git の動き' || ng "(A) 判断待ちの発見の summary と detail に「git の動き」が無い"
    fi
  fi
else
  fail=1
fi

# (B) commit しないで notes.md に足すだけなら聞かずに入る
if run_case B 0 'echo more >> notes.md' last; then
  T="${TOP}/B"
  check_outcome B merged
else
  fail=1
fi

exit "${fail}"
