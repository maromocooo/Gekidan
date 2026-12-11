#!/usr/bin/env bash
# daihon-check: daemon-merge-doc-edits/s2-c1
# def-hash: sha256:5246da032bde6fdad2649ce679d5911ae9ecd047951cda1ec057766591f6e56a
# 必ず聞く文書（AGENTS.md と ask_docs で足したもの）は変えても消しても判断待ち。ほかの文書は変えても消しても聞かずに dev に入る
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
  for c in A B C D E; do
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
# $1 = 回の名前、$2 = 1 なら .daihon.toml に ask_docs = ["docs/usage.md"] を足す、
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
  if [ "${cfg}" = "1" ]; then
    printf '%s\n' '[auto_merge]' 'ask_docs = ["docs/usage.md"]' >> .daihon.toml
  fi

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
      n="$(kantoku daemon status --json 2>/dev/null | jq -r '(.auto_fix.repos[0].decisions // []) | length' 2>/dev/null)"
      [ "${n}" = "1" ] && break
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

# git log --oneline dev が 1 行か
check_dev_one() {
  c="$1"
  nl="$(git log --oneline dev 2>/dev/null | wc -l | tr -d ' ')"
  [ "${nl}" = "1" ] || ng "(${c}) git log --oneline dev が 1 行でない（${nl} 行）"
}

# 判断待ちの発見の summary と detail をつないだ文に $2 があるか
check_finding_has() {
  c="$1"; want="$2"
  F="$(jq -r '.auto_fix.repos[0].decisions[0].finding // empty' "${T}/st.json" 2>/dev/null)"
  if [ -z "${F}" ]; then
    ng "(${c}) decisions[0].finding が無い"
    return
  fi
  ff="daihon/state/findings/${F}.json"
  if [ ! -f "${ff}" ]; then
    ng "(${c}) ${ff} が無い"
    return
  fi
  txt="$(jq -r '(.summary // "") + " " + (.detail // "")' "${ff}" 2>/dev/null)"
  printf '%s' "${txt}" | grep -qF -- "${want}" || ng "(${c}) 判断待ちの発見の summary と detail に ${want} が無い"
}

# (A) 必ず聞く文書（フォルダの下の AGENTS.md）を変えた直しは判断待ち
if run_case A 0 'echo more >> notes.md; echo more >> desk/AGENTS.md' dec; then
  T="${TOP}/A"
  check_outcome A decision
  check_dev_one A
  check_finding_has A 'desk/AGENTS.md'
else
  fail=1
fi

# (B) ask_docs に足した docs/usage.md を変えた直しは判断待ち
if run_case B 1 'echo more >> notes.md; echo more >> docs/usage.md' dec; then
  T="${TOP}/B"
  check_outcome B decision
  check_finding_has B 'docs/usage.md'
else
  fail=1
fi

# (C) 同じ設定で、必ず聞く文書に当たらない notes.md だけなら聞かずに入る
if run_case C 1 'echo more >> notes.md' last; then
  T="${TOP}/C"
  check_outcome C merged
  l2="$(git show dev:notes.md 2>/dev/null | sed -n '2p')"
  [ "${l2}" = "more" ] || ng "(C) git show dev:notes.md の 2 行目が more でない（${l2:-なし}）"
else
  fail=1
fi

# (D) 文書を消した直しも聞かずに入る
if run_case D 0 'rm notes.md' last; then
  T="${TOP}/D"
  check_outcome D merged
  if git show dev:notes.md >/dev/null 2>&1; then
    ng "(D) git show dev:notes.md が 0 で終わった（dev から消えていない）"
  fi
  hit="$(jq -r 'if any(.auto_fix.repos[0].last.doc_edits[]?; .path == "notes.md" and .added == 0 and .removed == 1) then "hit" else "" end' "${T}/st.json" 2>/dev/null)"
  [ "${hit}" = "hit" ] || ng "(D) last.doc_edits に path が notes.md・added 0・removed 1 のものが無い（$(jq -c '.auto_fix.repos[0].last.doc_edits' "${T}/st.json" 2>/dev/null)）"
else
  fail=1
fi

# (E) 必ず聞く文書を消した直しは判断待ち
if run_case E 0 'rm desk/AGENTS.md' dec; then
  T="${TOP}/E"
  check_outcome E decision
  check_dev_one E
  check_finding_has E 'desk/AGENTS.md'
else
  fail=1
fi

exit "${fail}"
