#!/usr/bin/env bash
# daihon-check: sakka-prompt-in-file/s1-c2
# def-hash: sha256:b59c6356c40e414caa9a2f9fa823234f720e7a63cbb2af7e88eccde79245d0b6
# 既定の claude の write と brief で、指示の全文が 32768 バイト以下の分けたファイルに、印つきで分けて置かれることを確かめる。
set -u

ROOT="$(pwd)"
SAKKA_BIN="${ROOT}/.tools/bin/sakka"
if [ ! -x "${SAKKA_BIN}" ]; then
  echo "sakka の実行ファイルが無い（.tools/bin/sakka）" >&2
  exit 77
fi
if ! command -v git >/dev/null 2>&1; then
  echo "git が無い" >&2
  exit 77
fi

W="$(mktemp -d)"
trap 'rm -rf "${W}"' EXIT

export GIT_AUTHOR_NAME=tester GIT_AUTHOR_EMAIL=tester@example.invalid
export GIT_COMMITTER_NAME=tester GIT_COMMITTER_EMAIL=tester@example.invalid

# 見本を写して commit を 1 つ作る
cp -R "${ROOT}/Daihon/examples/v2" "${W}/app" || { echo "NG: 見本を写せない"; exit 1; }
(
  cd "${W}/app" &&
  git init -q &&
  git add -A &&
  git commit -q -m init
) || { echo "NG: 写しで git の commit を作れない"; exit 1; }

# 一覧をふくらませて commit する
list="${W}/app/daihon/scenarios.md"
if ! grep -q '^### セッション' "${list}"; then
  echo "NG: 写しの一覧に ### セッション の行が無い"
  exit 1
fi
awk '
  { print }
  !done && $0 ~ /^### セッション/ {
    for (i = 1; i <= 2000; i++) printf("- `pad-%04d` [P3] @solo-dev: ふくらませるための行 %04d\n", i, i)
    done = 1
  }
' "${list}" > "${W}/list.tmp" && mv "${W}/list.tmp" "${list}"
grep -q '`pad-2000`' "${list}" || { echo "NG: 一覧をふくらませられない"; exit 1; }
( cd "${W}/app" && git add -A && git commit -q -m pad ) || { echo "NG: ふくらませた一覧を commit できない"; exit 1; }

# 偽の claude
mkdir -p "${W}/fakebin"
cat > "${W}/fakebin/claude" <<'EOF'
#!/bin/sh
W="$(cd "$(dirname "$0")/.." && pwd)"
n=$(cat "${W}/n" 2>/dev/null || echo 0)
n=$((n + 1))
echo "${n}" > "${W}/n"
mkdir -p "${W}/snap-${n}" "${W}/args-${n}"
if [ -d "${W}/app/.daihon/sakka/prompts" ]; then
  cp -R "${W}/app/.daihon/sakka/prompts/." "${W}/snap-${n}/"
fi
printf '%s' "${SAKKA_PROMPT_FILE-}" > "${W}/path-${n}.txt"
i=0
for a in "$@"; do
  i=$((i + 1))
  printf '%s' "${a}" > "${W}/args-${n}/$(printf '%03d' "${i}")"
done
exit 0
EOF
chmod +x "${W}/fakebin/claude"

printf '## やってほしいこと\n\nセッションの一覧を見やすくしてほしい。\n' > "${W}/brief.md"

export SAKKA_AGENT_CMD=
export SAKKA_AGENT_ONESHOT_CMD=
export SAKKA_AGENT=
export PATH="${W}/fakebin:${ROOT}/.tools/bin:${PATH}"

cd "${W}/app" || exit 1
sakka write --agent claude --no-commit --root . < /dev/null > "${W}/out-write.txt" 2>&1
sakka brief "${W}/brief.md" --agent claude --json --no-commit --root . < /dev/null > "${W}/out-brief.txt" 2>&1
cd "${ROOT}" || exit 1

total="$(cat "${W}/n" 2>/dev/null || echo 0)"
if [ "${total}" -ne 2 ]; then
  echo "NG: 偽の claude の起動が 2 回でなく ${total} 回（write: $(head -n 1 "${W}/out-write.txt")／brief: $(head -n 1 "${W}/out-brief.txt")）"
  exit 1
fi

fail=0
ng() { echo "NG: $*"; fail=1; }

# 値から .daihon/sakka/prompts/ の下の相対の場所を取り出す（無ければ失敗）
rel_of() {
  case "$1" in
    *.daihon/sakka/prompts/?*) printf '%s' "${1##*.daihon/sakka/prompts/}" ;;
    *) return 1 ;;
  esac
}

for n in 1 2; do
  tag="${n} 回め"
  [ "${n}" -eq 1 ] && tag="1 回め（write）"
  [ "${n}" -eq 2 ] && tag="2 回め（brief）"
  snap="${W}/snap-${n}"
  pf="$(cat "${W}/path-${n}.txt" 2>/dev/null)"
  if ! prel="$(rel_of "${pf}")"; then
    ng "${tag} の SAKKA_PROMPT_FILE が .daihon/sakka/prompts/ の下を指さない（値: ${pf}）"
    continue
  fi
  full="${snap}/${prel}"
  if [ ! -f "${full}" ]; then
    ng "${tag} の全文のファイル（${prel}）が写した中に無い"
    continue
  fi

  # 分けたファイル（全文のファイル以外）
  ( cd "${snap}" && find . -type f | sed 's|^\./||' | LC_ALL=C sort ) > "${W}/all-${n}.txt"
  grep -vxF -- "${prel}" "${W}/all-${n}.txt" > "${W}/split-${n}.txt"
  N="$(grep -c . "${W}/split-${n}.txt")"
  if [ "${N}" -lt 5 ]; then
    ng "${tag} の分けたファイルが 5 個以上でなく ${N} 個"
    continue
  fi

  # どれも同じ 1 つのフォルダ
  : > "${W}/dirs-${n}.txt"
  while IFS= read -r f; do
    case "${f}" in
      */*) printf '%s\n' "${f%/*}" >> "${W}/dirs-${n}.txt" ;;
      *) printf '.\n' >> "${W}/dirs-${n}.txt" ;;
    esac
  done < "${W}/split-${n}.txt"
  dirs="$(LC_ALL=C sort -u "${W}/dirs-${n}.txt")"
  ndirs="$(printf '%s\n' "${dirs}" | grep -c .)"
  if [ "${ndirs}" -ne 1 ]; then
    ng "${tag} の分けたファイルが 1 つのフォルダに無い（${ndirs} か所）"
  else
    if [ "${dirs}" = "." ]; then
      cands=".daihon/sakka/prompts"
    else
      cands=".daihon/sakka/prompts/${dirs}"
    fi
    found=0
    for a in "${W}/args-${n}"/*; do
      [ -f "${a}" ] || continue
      if grep -qF -- "${cands}" "${a}"; then found=1; fi
    done
    if [ "${found}" -ne 1 ]; then
      ng "${tag} の引数のどれにも 分けたファイルのフォルダ（${cands}）の場所が無い"
    fi
  fi

  # 大きさ・印・つなぎ
  : > "${W}/joined-${n}"
  : > "${W}/lasts-${n}.txt"
  k=0
  while IFS= read -r f; do
    k=$((k + 1))
    p="${snap}/${f}"
    sz="$(wc -c < "${p}" | tr -d ' ')"
    if [ "${sz}" -gt 32768 ]; then
      ng "${tag} の分けたファイル ${f} が ${sz} バイトで 32768 を超える"
    fi
    last="$(tail -n 1 "${p}")"
    printf '%s\n' "${last}" >> "${W}/lasts-${n}.txt"
    if ! printf '%s\n' "${last}" | grep -qE "(^|[^0-9])${k}/${N}([^0-9]|\$)"; then
      ng "${tag} の ${k} 番めのファイル ${f} の最後の行に ${k}/${N} が無い（最後の行: ${last}）"
    fi
    sed '$d' "${p}" >> "${W}/joined-${n}"
    if [ "${k}" -eq 1 ]; then
      printf '%s' "${last}" > "${W}/first-last-${n}.txt"
    fi
  done < "${W}/split-${n}.txt"

  same=0
  if cmp -s "${W}/joined-${n}" "${full}"; then
    same=1
  else
    { cat "${W}/joined-${n}"; printf '\n'; } > "${W}/joined-nl-${n}"
    { cat "${full}"; printf '\n'; } > "${W}/full-nl-${n}"
    if cmp -s "${W}/joined-nl-${n}" "${full}" || cmp -s "${W}/joined-${n}" "${W}/full-nl-${n}"; then
      same=1
    fi
  fi
  if [ "${same}" -ne 1 ]; then
    ng "${tag} の分けたファイルを最後の行を除いてつないだものが、全文のファイルと同じでない（$(cmp "${W}/joined-${n}" "${full}" 2>&1 | sed 's/.* differ: //' | head -n 1)）"
  fi

  dup="$(LC_ALL=C sort "${W}/lasts-${n}.txt" | uniq -d | head -n 1)"
  if [ -n "${dup}" ]; then
    ng "${tag} の分けたファイルに、最後の行が同じものがある（${dup}）"
  fi
done

if [ -f "${W}/first-last-1.txt" ] && [ -f "${W}/first-last-2.txt" ]; then
  if cmp -s "${W}/first-last-1.txt" "${W}/first-last-2.txt"; then
    ng "1 回めと 2 回めの、最初のファイルの最後の行が同じ（$(cat "${W}/first-last-1.txt")）"
  fi
elif [ "${fail}" -eq 0 ]; then
  ng "1 回めと 2 回めの最初のファイルを比べられない"
fi

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
exit 0
