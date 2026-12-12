#!/usr/bin/env bash
# daihon-check: kantoku-prompt-not-arg/s1-c1
# def-hash: sha256:c3afb79d1b8d399f2202acdee07cce2cd865c2136571596f25a9378a6c6f22a3
# 頼みが大きくても、組み込みのエージェント（claude・codex・agy）への引数は小さく、全文は標準入力で届くことを確かめる。
set -u

ROOT="$(pwd)"

for tool in jq git; do
  if ! command -v "${tool}" >/dev/null 2>&1; then
    echo "${tool} が見つからないため実行できない" >&2
    exit 77
  fi
done
if [ ! -x "${ROOT}/.tools/bin/kantoku" ] && ! command -v kantoku >/dev/null 2>&1; then
  echo "kantoku が見つからないため実行できない" >&2
  exit 77
fi
if [ ! -d "${ROOT}/Daihon/examples/v2" ]; then
  echo "NG: Daihon/examples/v2 が無い"
  exit 1
fi

made_tmp=0
if [ ! -d "${ROOT}/.tmp" ]; then
  mkdir -p "${ROOT}/.tmp" || { echo "NG: .tmp を作れない"; exit 1; }
  made_tmp=1
fi
T="$(mktemp -d "${ROOT}/.tmp/try-kpa.XXXXXX")" || { echo "NG: 一時フォルダを作れない"; exit 1; }
cleanup() {
  rm -rf "${T}"
  if [ "${made_tmp}" = 1 ]; then
    rmdir "${ROOT}/.tmp" 2>/dev/null || true
  fi
}
trap cleanup EXIT

export KANTOKU_STATE_DIR="${T}/s" KANTOKU_DB_PATH="${T}/k.db" KANTOKU_STRONG_MODEL=none
export PATH="${T}/bin:${ROOT}/Daihon/examples/sample-project:${ROOT}/.tools/bin:${PATH}"

names="claude codex agy"

# 偽のエージェント
mkdir -p "${T}/bin"
for n in ${names}; do
  cat > "${T}/bin/${n}" <<EOF
#!/bin/sh
if [ "\${1:-}" = "--version" ]; then
  echo "0.0.0 (fake)"
  exit 0
fi
echo call >> "${T}/calls-${n}"
mkdir -p "${T}/args-${n}"
i=0
for a in "\$@"; do
  i=\$((i + 1))
  printf '%s' "\$a" > "${T}/args-${n}/\$(printf '%04d' "\$i")"
done
{
  echo "DAIHON_AGENT=\${DAIHON_AGENT-}"
  echo "DAIHON_INTERNAL_RUN=\${DAIHON_INTERNAL_RUN-}"
} > "${T}/env-${n}"
cat > "${T}/stdin-${n}"
exit 0
EOF
  chmod +x "${T}/bin/${n}"
done

# 要件を足すための行
pad="${T}/pad.txt"
i=1
while [ "${i}" -le 3000 ]; do
  printf -- '- pad-%04d: ふくらませるための要件 %04d\n' "${i}" "${i}"
  i=$((i + 1))
done > "${pad}"

for n in ${names}; do
  w="${T}/w-${n}"
  cp -R "${ROOT}/Daihon/examples/v2" "${w}" || { echo "NG: 見本を写せない（${n}）"; exit 1; }
  f="${w}/daihon/scenarios/session-handoff.md"
  # `## 要件` の節の最後の要件の行の直後に足す
  last="$(awk '
    /^## / { insec = ($0 == "## 要件") ; next }
    insec && /^- / { ln = NR }
    END { print ln + 0 }
  ' "${f}")"
  if [ "${last}" -eq 0 ]; then
    echo "NG: 写しの session-handoff.md に要件の行が見つからない"
    exit 1
  fi
  awk -v ln="${last}" -v padf="${pad}" '
    { print }
    NR == ln { while ((getline l < padf) > 0) print l }
  ' "${f}" > "${f}.new" && mv "${f}.new" "${f}"
  ( cd "${w}" && git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base ) \
    || { echo "NG: 写しで git の準備ができない（${n}）"; exit 1; }
done

for n in ${names}; do
  ( cd "${T}/w-${n}" && kantoku fix --scenario session-handoff --yes --no-model --max-retries 1 --worker "${n}" --json < /dev/null > "${T}/out-${n}.json" 2> "${T}/err-${n}.txt" )
done

fail=0
ng() { echo "NG: $*"; fail=1; }

for n in ${names}; do
  # 呼ばれた
  if [ ! -s "${T}/calls-${n}" ] || [ "$(wc -l < "${T}/calls-${n}" | tr -d ' ')" -lt 1 ]; then
    ng "偽の ${n} が呼ばれていない（calls-${n} が無いか空）"
    continue
  fi
  # 引数の大きさと中身
  if [ -d "${T}/args-${n}" ]; then
    for a in "${T}/args-${n}"/*; do
      [ -e "${a}" ] || continue
      sz="$(wc -c < "${a}" | tr -d ' ')"
      if [ "${sz}" -gt 16384 ]; then
        ng "${n} の引数 $(basename "${a}") が ${sz} バイトで 16384 バイトを超える"
      fi
      if grep -q 'pad-0001' "${a}" || grep -q 'pad-3000' "${a}"; then
        ng "${n} の引数 $(basename "${a}") に pad-0001 か pad-3000 がある"
      fi
    done
  fi
  # 標準入力
  s="${T}/stdin-${n}"
  if [ ! -f "${s}" ]; then
    ng "${n} の標準入力の写しが無い"
  else
    grep -q 'pad-0001' "${s}" || ng "${n} の標準入力に pad-0001 が無い"
    grep -q 'pad-3000' "${s}" || ng "${n} の標準入力に pad-3000 が無い"
    ssz="$(wc -c < "${s}" | tr -d ' ')"
    if [ "${ssz}" -le 131072 ]; then
      ng "${n} の標準入力が ${ssz} バイトで 131072 バイトより大きくない"
    fi
  fi
  # 環境変数
  e="${T}/env-${n}"
  if [ ! -f "${e}" ]; then
    ng "${n} の環境変数の写しが無い"
  else
    grep -q 'kantoku-developer' "${e}" || ng "${n} の env に kantoku-developer が無い"
    grep -q '1' "${e}" || ng "${n} の env に 1 が無い"
  fi
done

# codex: 引数のどれか 1 つがちょうど `-`
found=0
if [ -d "${T}/args-codex" ]; then
  for a in "${T}/args-codex"/*; do
    [ -e "${a}" ] || continue
    if [ "$(cat "${a}"; printf x)" = "-x" ]; then
      found=1
    fi
  done
fi
[ "${found}" = 1 ] || ng "codex の引数に、ちょうど - のものが無い"

# agy: --input-format stream-json と --output-format stream-json
in_ok=0
out_ok=0
prev=""
if [ -d "${T}/args-agy" ]; then
  for a in "${T}/args-agy"/*; do
    [ -e "${a}" ] || continue
    v="$(cat "${a}"; printf x)"
    v="${v%x}"
    if [ "${prev}" = "--input-format" ] && [ "${v}" = "stream-json" ]; then in_ok=1; fi
    if [ "${prev}" = "--output-format" ] && [ "${v}" = "stream-json" ]; then out_ok=1; fi
    prev="${v}"
  done
fi
[ "${in_ok}" = 1 ] || ng "agy の引数に --input-format のすぐあとの stream-json が無い"
[ "${out_ok}" = 1 ] || ng "agy の引数に --output-format のすぐあとの stream-json が無い"
if [ -f "${T}/stdin-agy" ]; then
  lines="$(wc -l < "${T}/stdin-agy" | tr -d ' ')"
  [ "${lines}" = 1 ] || ng "agy の標準入力が 1 行でない（wc -l が ${lines}）"
  jq -e . "${T}/stdin-agy" >/dev/null 2>&1 || ng "agy の標準入力が jq -e . で通らない"
fi

# 写しに .kantoku/prompts が残っていない
for n in ${names}; do
  if [ -d "${T}/w-${n}" ]; then
    if ( cd "${T}/w-${n}" && git status --porcelain ) | grep -q '\.kantoku/prompts'; then
      ng "${n} の写しの git status --porcelain に .kantoku/prompts がある"
    fi
  fi
done

if [ "${fail}" != 0 ]; then
  for n in ${names}; do
    if [ -s "${T}/err-${n}.txt" ]; then
      echo "--- kantoku fix の標準エラー（${n}、末尾） ---" >&2
      tail -n 5 "${T}/err-${n}.txt" >&2
    fi
  done
  exit 1
fi
exit 0
