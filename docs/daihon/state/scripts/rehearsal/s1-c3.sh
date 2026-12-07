#!/usr/bin/env bash
# daihon-check: rehearsal/s1-c3
# def-hash: sha256:b5415f1b88b4b225e4fd8225e11f9b3c7147591df47452c063e7cfe69423c1e2
# daihon context --for yakusha はペルソナとシナリオの 1 行と概要だけを出し、手順・チェック・要件を出さない
set -u
export PATH="${HOME}/Gekidan/.tools/bin:${HOME}/Gekidan/.tools/node/bin:${HOME}/.cargo/bin:${PATH}"

src="${HOME}/Gekidan/Daihon/examples/v2"
if [ ! -d "${src}" ]; then echo "見本 Daihon/examples/v2 がないので実行できない"; exit 77; fi
if ! command -v kantoku >/dev/null 2>&1; then echo "kantoku が見つからないので実行できない"; exit 77; fi
if ! command -v daihon >/dev/null 2>&1; then echo "daihon が見つからないので実行できない"; exit 77; fi

mkdir -p "${HOME}/Gekidan/.tmp"
d="$(mktemp -d "${HOME}/Gekidan/.tmp/verify-rehearsal-s1-c3.XXXXXX")"
trap 'rm -rf "${d}"' EXIT
w="${d}/try-rehearse"
cp -R "${src}" "${w}" || { echo "NG: 見本を写せない"; exit 1; }
cd "${w}" || exit 1
git init -q && git add -A && git -c user.name=verify -c user.email=verify@example.invalid commit -qm base \
  || { echo "NG: git の準備に失敗した"; exit 1; }

# 前の手順（s1-c1・s1-c2）を同じ写しで踏んでおく（結果はここでは確かめない）
KANTOKU_STRONG_MODEL=none kantoku rehearse --root . session-start >/dev/null 2>&1
KANTOKU_STRONG_MODEL=none kantoku rehearse --root . session-handoff >/dev/null 2>&1

out="$(daihon context --scenario session-start --for yakusha 2>&1)"
code=$?
printf '%s\n' "${out}"
if [ "${code}" -ne 0 ]; then echo "（終了コード ${code}）"; fi

ok=0

# ペルソナ solo-dev の定義（見本のペルソナファイルの中身の行）が全部出る
pfile="daihon/personas/solo-dev.md"
if [ ! -f "${pfile}" ]; then echo "NG: 見本にペルソナ solo-dev のファイルがない"; exit 1; fi
missing=""
while IFS= read -r line; do
  case "${line}" in ''|'---') continue ;; esac
  if ! printf '%s\n' "${out}" | grep -qF -- "${line}"; then missing="${line}"; break; fi
done < "${pfile}"
if [ -n "${missing}" ]; then echo "NG: ペルソナ solo-dev の定義が出ない（欠けた行: ${missing}）"; ok=1; fi
if ! printf '%s\n' "${out}" | grep -qF 'id: solo-dev'; then echo "NG: ペルソナ solo-dev の id が出ない"; ok=1; fi

# シナリオの 1 行
if ! printf '%s\n' "${out}" | grep -qF '作業セッションを作り、一覧で確かめる'; then
  echo "NG: シナリオの 1 行「作業セッションを作り、一覧で確かめる」が出ない"; ok=1; fi

# 概要（見本のシナリオファイルの「## 概要」の中身の行）
sfile="daihon/scenarios/session-start.md"
summary="$(awk '/^## /{ insec = ($0 == "## 概要"); next } insec && NF' "${sfile}")"
if [ -z "${summary}" ]; then echo "NG: 見本のシナリオ session-start に概要が見つからない"; exit 1; fi
missing=""
while IFS= read -r line; do
  if ! printf '%s\n' "${out}" | grep -qF -- "${line}"; then missing="${line}"; break; fi
done <<EOF
${summary}
EOF
if [ -n "${missing}" ]; then echo "NG: シナリオの概要が出ない（欠けた行: ${missing}）"; ok=1; fi

# 出てはいけないもの
if printf '%s\n' "${out}" | grep -qF 'sample-cli init'; then echo "NG: 手順の sample-cli init が出ている"; ok=1; fi
if printf '%s\n' "${out}" | grep -qF 's1-c1'; then echo "NG: チェックの s1-c1 が出ている"; ok=1; fi
if printf '%s\n' "${out}" | grep -qF '## 要件'; then echo "NG: ## 要件 が出ている"; ok=1; fi

exit "${ok}"
