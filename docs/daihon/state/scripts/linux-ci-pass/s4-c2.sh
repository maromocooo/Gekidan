#!/usr/bin/env bash
# daihon-check: linux-ci-pass/s4-c2
# def-hash: sha256:9a85fcbe2c6d8b806a53af1a73d4f5f8d4367fb0b7da25d9e25aea9e43834206
# daihon status と daihon view（タグを外した文）の両方で、先行調査 headless-linux の「可」が
# CI の結果だと分かる言葉と run の URL つきで出て、人が確かめた結果としては出ていないことを確かめる。
set -u

export PATH="${HOME}/Gekidan/.tools/bin:${HOME}/.cargo/bin:${PATH}"
if ! command -v daihon >/dev/null 2>&1; then
  echo "daihon が見つからない（この環境では実行できない）"
  exit 77
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

if ! daihon status > "${d}/status.txt" 2>&1; then
  echo "NG: daihon status が 0 でない終了コードで終わった"
  exit 1
fi
if ! daihon view --out "${d}/ci-view.html" > "${d}/view.log" 2>&1; then
  echo "NG: daihon view --out が 0 でない終了コードで終わった"
  exit 1
fi
sed -e 's/<[^>]*>/ /g' "${d}/ci-view.html" > "${d}/ci-view.txt"

# headless-linux の項目（headless-linux.json のようなファイル名の言及は除く）の行と、
# それより深く字下げされた続きの行（最大 6 行）を取り出す。
# このチェック自身の文（期待の言い回し）を写した行は項目として数えない。
extract() {
  awk '
    function ind(s) { match(s, /^[ \t]*/); return RLENGTH }
    /人が確かめた結果としては出ていない/ { n = 0; next }
    /(^|[^A-Za-z0-9_-])headless-linux([^A-Za-z0-9_.-]|$)/ { print; base = ind($0); n = 6; next }
    n > 0 && $0 !~ /^[ \t]*$/ && ind($0) > base { print; n--; next }
    { n = 0 }
  ' "$1"
}

check() {
  label="$1"
  file="$2"
  entry="${d}/${label}.entry"
  extract "${file}" > "${entry}"
  if [ ! -s "${entry}" ]; then
    echo "NG: ${label} に先行調査 headless-linux の項目が出ない"
    return 1
  fi
  ng=0
  if ! grep -q '可' "${entry}"; then
    echo "NG: ${label} の headless-linux の項目に「可」が出ない"
    ng=1
  fi
  if ! grep -q -E '(^|[^A-Za-z0-9_-])(CI|ci)([^A-Za-z0-9_-]|$)' "${entry}"; then
    echo "NG: ${label} の headless-linux の項目に CI の結果だと分かる言葉が出ない"
    ng=1
  fi
  if ! grep -q -E 'https://github\.com/[^ ]*/actions/runs/[0-9]+' "${entry}"; then
    echo "NG: ${label} の headless-linux の項目に run の URL が出ない"
    ng=1
  fi
  if grep -q -E '人が確かめた|あなたが(実機で)?確かめた|by: ?human|（human' "${entry}"; then
    echo "NG: ${label} の headless-linux の項目が人の確かめた結果として出ている"
    ng=1
  fi
  return "${ng}"
}

rc=0
check "daihon-status" "${d}/status.txt" || rc=1
check "ci-view.txt" "${d}/ci-view.txt" || rc=1
exit "${rc}"
