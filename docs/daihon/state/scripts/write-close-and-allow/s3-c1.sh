#!/usr/bin/env bash
# daihon-check: write-close-and-allow/s3-c1
# def-hash: sha256:d90544f09bf1629f8ac1e5b16efbd2b594d67bd04eba266fd3b8792c7d496a18
# README（英語・日本語）のエージェントを差し替える節に、許すコマンドの一覧と
# 許さないコマンド、--allowedTools の例（daihon check などを含まない）があるかを見る。
set -u

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

fail=0

check_one() {
  file="$1"
  heading="$2"
  label="$3"
  if [ ! -f "${file}" ]; then
    echo "NG: ${file} が無い"
    fail=1
    return
  fi
  sec="${d}/${label}.section"
  # 見出しの行から、次の "## " 見出しの前まで（### は含む）
  awk -v h="${heading}" '
    /^## / { p = ($0 == h) ; if (p) found = 1 }
    p { print }
  ' "${file}" > "${sec}"
  if [ ! -s "${sec}" ]; then
    echo "NG: ${file} に「${heading}」の節が無い"
    fail=1
    return
  fi

  # コードブロックの外のインラインコードを 1 行に 1 つずつ取り出す
  inl="${d}/${label}.inline"
  awk '
    /^[ \t]*```/ { inblk = !inblk; next }
    inblk { next }
    {
      s = $0
      while ((i = index(s, "`")) > 0) {
        s = substr(s, i + 1)
        j = index(s, "`")
        if (j == 0) break
        print substr(s, 1, j - 1)
        s = substr(s, j + 1)
      }
    }
  ' "${sec}" > "${inl}"

  for cmd in "daihon status" "daihon validate" "daihon diff" "daihon spec" "daihon init" \
             "sakka validate" "sakka summary" "sakka prompt" \
             "kantoku spike list" "kantoku manual" \
             "git status" "git diff" "git log" \
             "daihon check" "daihon approve"; do
    found=0
    while IFS= read -r c; do
      case "${c}" in
        "${cmd}"*) found=1; break ;;
      esac
    done < "${inl}"
    if [ "${found}" -ne 1 ]; then
      echo "NG: ${file} の「${heading}」の節に「${cmd}」で始まるインラインコードが無い"
      fail=1
    fi
  done

  # --allowedTools を含むコードブロックを 1 つずつ書き出す
  blkdir="${d}/${label}.blocks"
  mkdir -p "${blkdir}"
  awk -v dir="${blkdir}" '
    /^[ \t]*```/ {
      if (inblk) { close(f); inblk = 0 } else { inblk = 1; n++; f = dir "/" n }
      next
    }
    inblk { print > f }
  ' "${sec}"
  nallow=0
  for b in "${blkdir}"/*; do
    [ -f "${b}" ] || continue
    if grep -qF -- '--allowedTools' "${b}"; then
      nallow=$((nallow + 1))
      for bad in 'daihon check' 'daihon approve' 'Bash(daihon:*)' 'Bash(daihon *)' 'Bash(daihon)'; do
        if grep -qF -- "${bad}" "${b}"; then
          echo "NG: ${file} の「${heading}」の節の --allowedTools のコードブロックに「${bad}」がある"
          fail=1
        fi
      done
    fi
  done
  if [ "${nallow}" -lt 1 ]; then
    echo "NG: ${file} の「${heading}」の節に --allowedTools を含むコードブロックが無い"
    fail=1
  fi
}

check_one "Sakka/README.md" "## Replacing the agent" en
check_one "Sakka/README.ja.md" "## エージェントの差し替え" ja

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
echo "OK: 両方の README の節に、許すコマンド・許さないコマンド・--allowedTools の例がある"
exit 0
