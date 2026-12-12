#!/usr/bin/env bash
# daihon-check: browser-view/s1-c14
# def-hash: sha256:4f062fc789dd4fb69a23d284f61f0e8fe25bb8cc30209e9158406da8f6fd1460
# ペルソナを solo-dev の 1 人だけにした見本で daihon view --out を書き出し、
# シナリオの行（見送りを含む）に優先度と ID が添えられ、@solo-dev が添えられないこと、
# ペルソナの欄に solo-dev が出ることを確かめる。
set -u

ROOT="$(pwd)"
if ! command -v daihon >/dev/null 2>&1; then
  PATH="${HOME}/Gekidan/.tools/bin:${PATH}"
fi
if ! command -v daihon >/dev/null 2>&1; then
  echo "daihon が見つからないので確かめられない" >&2
  exit 77
fi
if [ ! -d "${ROOT}/Daihon/examples/v2/daihon" ]; then
  echo "NG: Daihon/examples/v2/daihon が無い"
  exit 1
fi

mkdir -p "${ROOT}/.tmp"
D="$(mktemp -d "${ROOT}/.tmp/try-view-one.XXXXXX")" || { echo "NG: 一時フォルダを作れない"; exit 1; }
trap 'rm -rf "${D}"' EXIT

(
  export GIT_AUTHOR_NAME=kantoku-verify GIT_AUTHOR_EMAIL=verify@example.invalid
  export GIT_COMMITTER_NAME=kantoku-verify GIT_COMMITTER_EMAIL=verify@example.invalid
  cp -R "${ROOT}/Daihon/examples/v2/." "${D}" && cd "${D}" \
    && rm daihon/personas/two-machine-dev.md \
    && perl -pi -e 's/\@two-machine-dev/\@solo-dev/g; s/\@solo-dev \@solo-dev/\@solo-dev/g' daihon/scenarios.md \
    && git init -q && git add -A && git commit -qm base \
    && daihon view --out view.html \
    && sed -e 's/<[^>]*>/ /g' view.html > view.txt
) > "${D}.log" 2>&1
code=$?
out="$(cat "${D}.log" 2>/dev/null)"
rm -f "${D}.log"
if [ "${code}" -ne 0 ]; then
  echo "${out}" | tail -n 5
  echo "NG: 手順の終了コードが ${code} で 0 でない"
  exit 1
fi

txt="${D}/view.txt"
fail=0

# シナリオの欄（「シナリオ」の見出しから「ペルソナ」の見出しの前まで。見送りの欄を含む）
awk '
  { t=$0; gsub(/^[ \t]+|[ \t]+$/, "", t) }
  t=="ペルソナ" { exit }
  t=="シナリオ" { on=1 }
  on { print }
' "${txt}" > "${D}/rows.txt"
# ペルソナの欄（「ペルソナ」の見出しから最後まで）
awk '
  { t=$0; gsub(/^[ \t]+|[ \t]+$/, "", t) }
  t=="ペルソナ" { on=1 }
  on { print }
' "${txt}" > "${D}/persona.txt"

if [ ! -s "${D}/rows.txt" ]; then
  echo "NG: view.txt にシナリオの欄が見つからない"
  exit 1
fi

# 台本の一覧から、行の ID と優先度（あれば）を拾う（稼働中と見送りの両方）
grep -E '^- `[a-z0-9-]+`' "${D}/daihon/scenarios.md" \
  | perl -ne 'if (/^- `([a-z0-9-]+)`(?:\s*\[(P[0-3])\])?/) { print $1, " ", (defined $2 ? $2 : "-"), "\n" }' \
  > "${D}/ids.txt"
n="$(wc -l < "${D}/ids.txt" | tr -d ' ')"
if [ "${n}" -eq 0 ]; then
  echo "NG: 台本の一覧からシナリオの行を拾えない"
  exit 1
fi

while read -r id pri; do
  [ -n "${id}" ] || continue
  pat="(^|[^A-Za-z0-9-])${id}([^A-Za-z0-9-]|\$)"
  if ! grep -Eq "${pat}" "${D}/rows.txt"; then
    echo "NG: シナリオの欄に ${id} の行（ID）が無い"
    fail=1
    continue
  fi
  if [ "${pri}" != "-" ]; then
    if ! grep -E "${pat}" "${D}/rows.txt" | grep -Eq "(^|[^A-Za-z0-9])${pri}([^A-Za-z0-9]|\$)"; then
      echo "NG: シナリオの欄の ${id} の行に優先度 ${pri} が添えられていない"
      fail=1
    fi
  fi
  if grep -E "${pat}" "${txt}" | grep -q '@solo-dev'; then
    echo "NG: ${id} の行に @solo-dev が添えられている"
    fail=1
  fi
done < "${D}/ids.txt"

c="$(grep -c '@solo-dev' "${D}/rows.txt")"
if [ "${c}" -ne 0 ]; then
  echo "NG: シナリオの欄に @solo-dev が ${c} 行ある"
  fail=1
fi

if [ ! -s "${D}/persona.txt" ]; then
  echo "NG: view.txt にペルソナの欄が見つからない"
  fail=1
elif ! grep -q 'solo-dev' "${D}/persona.txt"; then
  echo "NG: ペルソナの欄に solo-dev が出ない"
  fail=1
fi

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
echo "OK: シナリオ ${n} 行に優先度と ID があり、@solo-dev は添えられず、ペルソナの欄に solo-dev が出る"
exit 0
