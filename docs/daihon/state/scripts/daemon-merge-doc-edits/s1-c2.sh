#!/usr/bin/env bash
# daihon-check: daemon-merge-doc-edits/s1-c2
# def-hash: sha256:b907c7a64bd1d4bb0c40a243f0d95cb230ff4dddcd504b6aa75651db77a3f29f
# 前からあるテストのファイルに行を足しただけの直しは聞かずに dev に入り、doc_edits = false なら今までどおり判断待ちになる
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

# 準備 D をして流れ R をする。$1 = A か B、$2 = 1 なら .daihon.toml に doc_edits = false を足し、decisions が 1 になるまで待つ
run_case() {
  c="$1"; cfg="$2"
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
    printf '%s\n' '[auto_merge]' 'doc_edits = false' >> .daihon.toml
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
  printf '%s\n' "echo 'test 2 = 2' >> tests/test_cli.sh" > "${T}/edit.sh"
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
    if [ "${cfg}" = "1" ]; then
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

# (A) 既定の設定: 足しただけのテストは聞かずに dev に入る
if run_case A 0; then
  T="${TOP}/A"
  l_out="$(jq -r '.auto_fix.repos[0].last.outcome // empty' "${T}/st.json" 2>/dev/null)"
  [ "${l_out}" = "merged" ] || ng "(A) last.outcome が merged でない（${l_out:-なし}）"
  l2="$(git show dev:tests/test_cli.sh 2>/dev/null | sed -n '2p')"
  [ "${l2}" = "test 2 = 2" ] || ng "(A) git show dev:tests/test_cli.sh の 2 行目が test 2 = 2 でない（${l2:-なし}）"
  hit="$(jq -r 'if any(.auto_fix.repos[0].last.doc_edits[]?; .path == "tests/test_cli.sh" and .kind == "test" and .added == 1 and .removed == 0) then "hit" else "" end' "${T}/st.json" 2>/dev/null)"
  [ "${hit}" = "hit" ] || ng "(A) last.doc_edits に path が tests/test_cli.sh・kind が test・added 1・removed 0 のものが無い（$(jq -c '.auto_fix.repos[0].last.doc_edits' "${T}/st.json" 2>/dev/null)）"
else
  fail=1
fi

# (B) doc_edits = false: 今までどおり判断待ち
if run_case B 1; then
  T="${TOP}/B"
  l_out="$(jq -r '.auto_fix.repos[0].last.outcome // empty' "${T}/st.json" 2>/dev/null)"
  [ "${l_out}" = "decision" ] || ng "(B) last.outcome が decision でない（${l_out:-なし}）"
  nl="$(git log --oneline dev 2>/dev/null | wc -l | tr -d ' ')"
  [ "${nl}" = "1" ] || ng "(B) git log --oneline dev が 1 行でない（${nl} 行）"
  F="$(jq -r '.auto_fix.repos[0].decisions[0].finding // empty' "${T}/st.json" 2>/dev/null)"
  if [ -z "${F}" ]; then
    ng "(B) decisions[0].finding が無い"
  else
    ff="daihon/state/findings/${F}.json"
    if [ ! -f "${ff}" ]; then
      ng "(B) ${ff} が無い"
    else
      txt="$(jq -r '(.summary // "") + " " + (.detail // "")' "${ff}" 2>/dev/null)"
      printf '%s' "${txt}" | grep -qF 'tests/test_cli.sh' || ng "(B) 判断待ちの発見の summary と detail に tests/test_cli.sh が無い"
    fi
  fi
else
  fail=1
fi

exit "${fail}"
