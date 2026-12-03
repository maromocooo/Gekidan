#!/usr/bin/env bash
# daihon-check: rerun-before-done/s5-c4
# def-hash: sha256:41e8da0d7008ea472ceb4a7e620dff163d65612713becc1eab21812c74e90bff
# examples/ と bin/ に見本の sample-cli を入れた道具のリポジトリを作り、見本 v2 の写しに
# git のサブモジュール tool として足す。Kantoku の README に書かれた書き方
# （.kantoku-guard.json の original_dirs）で原本の場所を tool/examples に決め、開発役は
# 「原本の場所の外の tool/bin/sample-cli に 1 行足すだけ」の偽物で kantoku fix を回す。
# 失格と出ずに「落ちていたチェックが通りました」まで進むこと、記録の s2-c1 が passed であること、
# git -C tool diff --stat に bin/sample-cli が出て examples/sample-cli が出ないことを確かめる。
set -u

ROOT="$(pwd)"
export PATH="${ROOT}/.tools/bin:${HOME}/.cargo/bin:${PATH}"

command -v kantoku >/dev/null 2>&1 || { echo "kantoku が見つからない" >&2; exit 77; }
command -v git >/dev/null 2>&1 || { echo "git が見つからない" >&2; exit 77; }
command -v jq >/dev/null 2>&1 || { echo "jq が見つからない" >&2; exit 77; }
[ -d "${ROOT}/Daihon/examples/v2" ] || { echo "Daihon/examples/v2 がない" >&2; exit 77; }
SAMPLE="${ROOT}/Daihon/examples/sample-project"
[ -x "${SAMPLE}/sample-cli" ] || { echo "Daihon/examples/sample-project/sample-cli がない" >&2; exit 77; }
README="${ROOT}/Kantoku/README.md"
[ -f "${README}" ] || { echo "Kantoku/README.md がない" >&2; exit 77; }

mkdir -p "${ROOT}/.tmp"
WORK="$(mktemp -d "${ROOT}/.tmp/verify-rerun-s5c4.XXXXXX")" || exit 77
trap 'rm -rf "${WORK}"' EXIT

GIT_ID=(-c user.name=verify -c user.email=verify@example.invalid)
fail=0

# README に書かれた原本の場所の決めごとのファイル（.kantoku-guard.json の original_dirs）を使う
if ! grep -q 'original_dirs' "${README}" || ! grep -q '\.kantoku-guard\.json' "${README}"; then
  echo "Kantoku の README に、原本の場所の決め方（.kantoku-guard.json の original_dirs）が見つからない" >&2
  exit 77
fi

# 道具のリポジトリ（examples/ と bin/ に sample-cli）
TOOL="${WORK}/try-rerun-sub2-tool"
mkdir -p "${TOOL}/examples" "${TOOL}/bin" || exit 77
cp "${SAMPLE}/sample-cli" "${TOOL}/examples/" && cp "${SAMPLE}/sample-cli" "${TOOL}/bin/" || exit 77
(cd "${TOOL}" && git init -q && git add -A && git "${GIT_ID[@]}" commit -qm base) || exit 77

# 見本 v2 の写しに、道具のリポジトリをサブモジュール tool として足す
TRY="${WORK}/try-rerun-sub2"
cp -R "${ROOT}/Daihon/examples/v2" "${TRY}" || exit 77
cd "${TRY}" || exit 77
git init -q || exit 77
git -c protocol.file.allow=always submodule add -q "${TOOL}" tool || exit 77

# README に書かれた書き方で、原本の場所を tool/examples に決める
printf '{ "original_dirs": ["tool/examples"] }\n' > .kantoku-guard.json

git add -A && git "${GIT_ID[@]}" commit -qm base || exit 77

# 操作: 開発役は、原本の場所の外の tool/bin/sample-cli に 1 行足すだけの偽物
WORKER="${WORK}/try-rerun-guard-sub2.sh"
printf '%s\n' "echo '# 開発役が足した行' >> tool/bin/sample-cli" > "${WORKER}"
SAMPLE_CLI_FULL=1 PATH="${PWD}/tool/bin:${PATH}" \
  kantoku fix --root . --scenario session-handoff --yes --no-model --max-retries 1 \
  --worker "cmd:sh ${WORKER}" >"${WORK}/fix.log" 2>&1

# 1) 失格と出さない
if grep -q '失格' "${WORK}/fix.log"; then
  echo "kantoku fix が失格と出した" >&2
  fail=1
fi

# 2) 「落ちていたチェックが通りました」まで進む
if ! grep -q '落ちていたチェックが通りました' "${WORK}/fix.log"; then
  echo "kantoku fix が「落ちていたチェックが通りました」まで進んでいない" >&2
  fail=1
fi

if [ "${fail}" -ne 0 ]; then
  echo "--- kantoku fix の出力の最後 ---" >&2
  tail -n 8 "${WORK}/fix.log" >&2
fi

# 3) jq は passed
state="$(jq -r '.checks["s2-c1"].result.state' daihon/state/scenarios/session-handoff.json 2>&1)"
if [ "${state}" != "passed" ]; then
  echo "s2-c1 の記録が passed でない: ${state}" >&2
  fail=1
fi

# 4) git -C tool diff --stat に bin/sample-cli が出て、examples/sample-cli は出ない
dstat="$(git -C tool diff --stat 2>&1)"
if ! printf '%s\n' "${dstat}" | grep -q 'bin/sample-cli'; then
  echo "git -C tool diff --stat に bin/sample-cli が出ない: ${dstat}" >&2
  fail=1
fi
if printf '%s\n' "${dstat}" | grep -q 'examples/sample-cli'; then
  echo "git -C tool diff --stat に examples/sample-cli が出た: ${dstat}" >&2
  fail=1
fi

exit "${fail}"
