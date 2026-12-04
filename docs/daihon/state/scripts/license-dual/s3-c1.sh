#!/usr/bin/env bash
# daihon-check: license-dual/s3-c1
# def-hash: sha256:b8bd9a2e9df93e002e1a0c86610834fc981010184c10e9fee2a966c682112423
# 8 つの README の、コードブロックの外にある最後の「## 」見出しから終わりまでが
# ライセンスの節で、MIT と Apache の語、同じフォルダの LICENSE-MIT・LICENSE-APACHE への
# 相対リンクがあり、リンク先のファイルが README と同じフォルダにあるかを確かめる。
set -u

for tool in awk grep head sed tail tr; do
  if ! command -v "${tool}" >/dev/null 2>&1; then
    echo "${tool} が無い"
    exit 77
  fi
done

fail=0

# コードブロック（``` か ~~~ で囲んだ部分）の外にある、最後の「## 」見出しの行番号
last_h2_line() {
  awk '
    /^ {0,3}(```|~~~)/ { infence = !infence; next }
    !infence && /^## / { n = NR }
    END { if (n) print n }
  ' "$1"
}

# 節の中に、同じフォルダのファイルへの相対リンク（[x](NAME) / [x](./NAME) / [x]: NAME）があるか
has_rel_link() {
  # $1 = 節のテキストのファイル, $2 = リンク先の名前
  local name="$2"
  grep -Eq "\]\((\./)?${name}([[:space:]]+\"[^\"]*\")?\)" "$1" \
    || grep -Eq "^[[:space:]]{0,3}\[[^]]+\]:[[:space:]]*<?(\./)?${name}>?([[:space:]]|$)" "$1"
}

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

for dir in . Daihon Kantoku Sakka; do
  for base in README.md README.ja.md; do
    if [ "${dir}" = "." ]; then
      f="${base}"
    else
      f="${dir}/${base}"
    fi
    if [ "${base}" = "README.md" ]; then
      want="## License"
    else
      want="## ライセンス"
    fi

    if [ ! -f "${f}" ]; then
      echo "NG: ${f} が無い"
      fail=1
      continue
    fi

    n="$(last_h2_line "${f}")"
    if [ -z "${n}" ]; then
      echo "NG: ${f} にコードブロックの外の「## 」見出しが無い"
      fail=1
      continue
    fi

    sec="${d}/section.txt"
    tail -n +"${n}" "${f}" | tr -d '\r' > "${sec}"
    heading="$(head -n 1 "${sec}" | sed -e 's/[[:space:]]*$//')"

    ok=1
    if [ "${heading}" != "${want}" ]; then
      echo "NG: ${f} の最後の見出しが「${heading}」（期待は「${want}」）"
      ok=0
    fi
    if ! grep -q 'MIT' "${sec}"; then
      echo "NG: ${f} の最後の節に MIT の語が無い"
      ok=0
    fi
    if ! grep -q 'Apache' "${sec}"; then
      echo "NG: ${f} の最後の節に Apache の語が無い"
      ok=0
    fi
    for lic in LICENSE-MIT LICENSE-APACHE; do
      if ! has_rel_link "${sec}" "${lic}"; then
        echo "NG: ${f} の最後の節に同じフォルダの ${lic} への相対リンクが無い"
        ok=0
      fi
      if [ ! -f "${dir}/${lic}" ]; then
        echo "NG: ${f} と同じフォルダに ${lic} が無い（${dir}/${lic}）"
        ok=0
      fi
    done

    if [ "${ok}" -eq 1 ]; then
      echo "OK: ${f}: ${heading} / MIT・Apache あり / ${dir}/LICENSE-MIT・${dir}/LICENSE-APACHE へのリンクとファイルあり"
    else
      fail=1
    fi
  done
done

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
exit 0
