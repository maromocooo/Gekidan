#!/usr/bin/env bash
# daihon-check: new-approve-commit/s2-c1
# def-hash: sha256:493cb2b4779ab84ec64bfc1c41e6a9a8c1d843285891a5b81c5c238588fdeb84
# gekidan new で作ったプロジェクトで、最初の daihon approve persona が
# daihon/state/approvals.json だけを dev に commit し、clone した先でも承認済みと出る。
set -u

# 目印の無いシェルが要る。目印があれば外さずに終わる
if [ -n "${DAIHON_AGENT:-}" ]; then
  echo "DAIHON_AGENT が空でないので、目印の無いシェルが要るこのチェックは確かめられない"
  exit 77
fi
# 中から呼ばれた印があると gekidan new は断るので、印も外さずに終わる
if [ -n "${GEKIDAN_INSIDE_RUN:-}" ]; then
  echo "GEKIDAN_INSIDE_RUN が空でないので、印の無いシェルが要るこのチェックは確かめられない"
  exit 77
fi
for c in git cargo awk; do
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

# 準備 N（s1-c1 と同じ。gekidan のビルドの置き場は、リポジトリのルートの .tmp/gekidan-target）
export CARGO_TARGET_DIR="${ROOT}/.tmp/gekidan-target"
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

if ! "${G}" new "${D}/app" --name app > "${D}/new.txt" 2>&1; then
  echo "NG: gekidan new が失敗した: $(head -c 300 "${D}/new.txt" | tr '\n' ' ')"
  exit 1
fi
cd "${D}/app" || { echo "NG: \$D/app に入れない"; exit 1; }

# Sakka が書いた形のペルソナと、一覧の 1 行
mkdir -p daihon/personas
cat > daihon/personas/plugin-user.md <<'EOP'
---
id: plugin-user
name: プラグインを使う人
---

## 人物像
端末を分割して、複数の作業を並べて進める。

## 目的
開いているペインをすぐに見渡したい。

## 前提知識
シェルの基本操作は分かる。
EOP
awk '{ print } /^## シナリオ[ \t]*$/ { print ""; print "- `pane-list` [P1] @plugin-user: 開いているペインの一覧を見る" }' \
  daihon/scenarios.md > "${D}/scenarios.md.new" && cp "${D}/scenarios.md.new" daihon/scenarios.md
if ! grep -qF -- '- `pane-list` [P1] @plugin-user:' daihon/scenarios.md; then
  echo "NG: 一覧 daihon/scenarios.md に ## シナリオ の見出しが無く、1 行を足せない"
  exit 1
fi
if ! { git add -A && git commit -qm persona; }; then
  echo "NG: ペルソナの commit に失敗した"
  exit 1
fi

daihon approve persona plugin-user > "${D}/out.txt" 2>&1
code=$?
echo "exit=${code}"
[ "${code}" -eq 0 ] || ng "daihon approve persona plugin-user の終了コードが 0 でない（exit=${code}）: $(head -c 300 "${D}/out.txt" | tr '\n' ' ')"

cnt="$(git rev-list --count HEAD 2>&1)"
echo "count=${cnt}"
[ "${cnt}" = "3" ] || ng "commit の数が 3 でない（${cnt}）"

br="$(git branch --show-current 2>&1)"
echo "branch=${br}"
[ "${br}" = "dev" ] || ng "ブランチが dev でない（${br}）"

files="$(git show --name-only --format= HEAD 2>&1 | awk 'NF')"
echo "head-files=$(printf '%s' "${files}" | tr '\n' ' ')"
[ "${files}" = "daihon/state/approvals.json" ] \
  || ng "HEAD の commit のファイルが daihon/state/approvals.json の 1 つだけでない（$(printf '%s' "${files}" | tr '\n' ' ')）"

st="$(git status --porcelain 2>&1)"
[ -z "${st}" ] || ng "git status --porcelain の出力が空でない: $(printf '%s' "${st}" | head -n 5 | tr '\n' ' ')"

if git clone -q "${D}/app" "${D}/clone" > "${D}/clone-err.txt" 2>&1; then
  cd "${D}/clone" || { ng "clone した先に入れない"; cd "${ROOT}" || true; exit 1; }
  daihon status > "${D}/status.txt" 2>&1
  echo "status-exit=$?"
  grep -F 'plugin-user' "${D}/status.txt" | grep -qF '承認済み' \
    || ng "clone した先の daihon status で plugin-user が承認済みと出ない: $(grep -F 'plugin-user' "${D}/status.txt" | head -n 2 | tr '\n' ' ')"
else
  ng "git clone に失敗した: $(head -c 200 "${D}/clone-err.txt" | tr '\n' ' ')"
fi

if [ "${fail}" -ne 0 ]; then
  echo "--- out.txt ---"; head -n 20 "${D}/out.txt"
fi
cd "${ROOT}" || true
exit "${fail}"
