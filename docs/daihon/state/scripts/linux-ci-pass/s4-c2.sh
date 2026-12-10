#!/usr/bin/env bash
# daihon-check: linux-ci-pass/s4-c2
# def-hash: sha256:aa906129d6fa196d34f62af1f5cd52bbfb78f571ed1fd1e3df3ae608200af831
# daihon status と daihon view（タグを外した文）の両方で、先行調査 headless-linux の「可」が
# 「CI の記録」「道具は run を確かめていない」と s4-c1 の run の URL つきで出て、
# headless-linux を含む行に「人の記録」「人が確かめた」が無いことを確かめる。
# ページはチェックの定義文そのものも載せる。このチェック自身の定義文（期待の言い回しの引用）の行は数えない。
set -u

export PATH="${HOME}/Gekidan/.tools/bin:${HOME}/.cargo/bin:${PATH}"
if ! command -v daihon >/dev/null 2>&1; then
  echo "daihon が見つからない（この環境では実行できない）" >&2
  exit 77
fi
if ! command -v jq >/dev/null 2>&1; then
  echo "jq が見つからない（この環境では実行できない）" >&2
  exit 77
fi

spike="docs/daihon/state/spikes/headless-linux.json"
if [ ! -f "${spike}" ]; then
  echo "NG: ${spike} が無い"
  exit 1
fi
url="$(jq -r '.evidence.run_url // empty' "${spike}")"
if [ -z "${url}" ]; then
  echo "NG: ${spike} の evidence.run_url が無い（s4-c1 の run の URL が取れない）"
  exit 1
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

# headless-linux を含む行（headless-linux.json などのファイル名の言及は除く）。
# このチェック自身の定義文を写した行は除く。
hl_lines() {
  grep -E '(^|[^A-Za-z0-9_-])headless-linux([^A-Za-z0-9_.-]|$)' "$1" \
    | grep -v -F '「人の記録」と「人が確かめた」が無い'
}

# 先行調査の項目として出ている行を取り出す。
# status: 「先行調査」の見出しの下（次の空行まで）の行。view: 「先行調査」の印がある行。
spike_lines_status() {
  awk '
    /^先行調査[ \t]*$/ { sec = 1; next }
    /^[ \t]*$/ { sec = 0; next }
    sec == 1 { print }
  ' "$1" | grep -E '(^|[^A-Za-z0-9_-])headless-linux([^A-Za-z0-9_.-]|$)'
}
spike_lines_view() {
  hl_lines "$1" | grep -F '先行調査'
}

check() {
  label="$1"
  file="$2"
  kind="$3"
  ng=0
  if [ "${kind}" = status ]; then
    spike_lines_status "${file}" > "${d}/${label}.spike"
  else
    spike_lines_view "${file}" > "${d}/${label}.spike"
  fi
  if [ ! -s "${d}/${label}.spike" ]; then
    echo "NG: ${label} に先行調査 headless-linux の項目が出ない"
    return 1
  fi
  # 1 行の中に、可・CI の記録・道具は run を確かめていない・run の URL がそろっていること
  if ! grep -F '可' "${d}/${label}.spike" \
      | grep -F 'CI の記録' \
      | grep -F '道具は run を確かめていない' \
      | grep -q -F "${url}"; then
    if ! grep -q -F '可' "${d}/${label}.spike"; then
      echo "NG: ${label} の先行調査 headless-linux に「可」が出ない"
    elif ! grep -q -F 'CI の記録' "${d}/${label}.spike"; then
      echo "NG: ${label} の先行調査 headless-linux に「CI の記録」が出ない"
    elif ! grep -q -F '道具は run を確かめていない' "${d}/${label}.spike"; then
      echo "NG: ${label} の先行調査 headless-linux に「道具は run を確かめていない」が出ない"
    elif ! grep -q -F "${url}" "${d}/${label}.spike"; then
      echo "NG: ${label} の先行調査 headless-linux に s4-c1 の run の URL（${url}）が出ない"
    else
      echo "NG: ${label} の先行調査 headless-linux の可・CI の記録・道具は run を確かめていない・run の URL が同じ項目にそろって出ない"
    fi
    ng=1
  fi
  hl_lines "${file}" > "${d}/${label}.hl"
  if grep -q -F '人の記録' "${d}/${label}.hl"; then
    echo "NG: ${label} の headless-linux を含む行に「人の記録」がある"
    ng=1
  fi
  if grep -q -F '人が確かめた' "${d}/${label}.hl"; then
    echo "NG: ${label} の headless-linux を含む行に「人が確かめた」がある"
    ng=1
  fi
  return "${ng}"
}

rc=0
check "daihon-status" "${d}/status.txt" status || rc=1
check "ci-view.txt" "${d}/ci-view.txt" view || rc=1
exit "${rc}"
