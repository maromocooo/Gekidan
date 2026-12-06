#!/usr/bin/env bash
# daihon-check: gekidan-new-project/s2-c1
# def-hash: sha256:be93c04115a0b8d2caa3463ab3e5a551e155bb2c01d71e72dc6da915cd343fbe
# gekidan new は、置き場にファイルがある・名前が登録済み・名前が id の形でない・目印 DAIHON_AGENT があるときに、何も作らずに断る。
set -u

# "$G" new "$D/first" を成り立たせるには目印の無いシェルが要る。目印があれば外さずに終わる
if [ -n "${DAIHON_AGENT:-}" ]; then
  echo "DAIHON_AGENT が空でないので、目印の無いシェルが要るこのチェックは確かめられない"
  exit 77
fi
for c in jq git cargo; do
  if ! command -v "${c}" >/dev/null 2>&1; then
    echo "${c} が見つからないので確かめられない"
    exit 77
  fi
done

ROOT="$(pwd)"
for t in kantoku sakka daihon; do
  if [ ! -x "${ROOT}/.tools/bin/${t}" ]; then
    echo ".tools/bin/${t} が無いので確かめられない"
    exit 77
  fi
done

# 準備 N
build_log="$(scripts/build-gekidan.sh 2>&1)"
if [ $? -ne 0 ]; then
  printf '%s\n' "${build_log}" | tail -n 5
  echo "NG: scripts/build-gekidan.sh が失敗した"
  exit 1
fi
G="$(scripts/tools-dir.sh)/gekidan"
D="$(mktemp -d)"
trap 'rm -rf "${D}"' EXIT
export GEKIDAN_HOME="${D}/home" KANTOKU_STATE_DIR="${D}/ks" KANTOKU_DB_PATH="${D}/k.db" PATH="${ROOT}/.tools/bin:${PATH}" \
  GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.invalid GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.invalid

fail=0
ng() { echo "NG: $*"; fail=1; }

mkdir -p "${D}/used" && touch "${D}/used/a.txt"
"${G}" new "${D}/first" --name first > "${D}/first.txt" 2>&1
echo "first: exit=$?"

"${G}" new "${D}/used" --name used > "${D}/a.txt" 2>&1
echo "exit=$?" >> "${D}/a.txt"
"${G}" new "${D}/second" --name first > "${D}/b.txt" 2>&1
echo "exit=$?" >> "${D}/b.txt"
"${G}" new "${D}/third" --name Third_App > "${D}/c.txt" 2>&1
echo "exit=$?" >> "${D}/c.txt"
DAIHON_AGENT=caller-x "${G}" new "${D}/fourth" --name fourth > "${D}/d.txt" 2>&1
echo "exit=$?" >> "${D}/d.txt"
"${G}" project list --json > "${D}/list.json" 2> "${D}/list-err.txt"

# 4 回とも exit= のあとが 0 でない
for k in a b c d; do
  line="$(grep -E '^exit=[0-9]+$' "${D}/${k}.txt" | tail -n 1)"
  echo "(${k}) ${line}"
  if [ "${line}" = "exit=0" ] || [ -z "${line}" ]; then
    ng "(${k}) の終了コードが 0 だった（${line}）: $(head -c 300 "${D}/${k}.txt" | tr '\n' ' ')"
  fi
done

# (a)
grep -qF 'gekidan project add' "${D}/a.txt" || ng "(a) の出力に gekidan project add が無い: $(head -c 300 "${D}/a.txt" | tr '\n' ' ')"
[ ! -e "${D}/used/.git" ] || ng "\$D/used/.git ができている"
used_list="$(cd "${D}/used" && ls -A)"
[ "${used_list}" = "a.txt" ] || ng "\$D/used の中が a.txt だけでない: $(printf '%s' "${used_list}" | tr '\n' ' ')"

# (d)
grep -qF 'DAIHON_AGENT' "${D}/d.txt" || ng "(d) の出力に DAIHON_AGENT が無い: $(head -c 300 "${D}/d.txt" | tr '\n' ' ')"

# 作られていないこと
for n in second third fourth; do
  [ ! -e "${D}/${n}" ] || ng "\$D/${n} ができている"
done

# list.json の名前は first だけ
if ! jq -e . "${D}/list.json" >/dev/null 2>&1; then
  ng "project list --json の出力が JSON として読めない: $(head -c 200 "${D}/list.json" "${D}/list-err.txt" | tr '\n' ' ')"
else
  names="$(jq -c '[.. | objects | .name? | strings] | unique' "${D}/list.json")"
  [ "${names}" = '["first"]' ] || ng "list.json の名前が first だけでない（${names}）"
fi

exit "${fail}"
