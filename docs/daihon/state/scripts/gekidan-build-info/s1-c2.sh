#!/usr/bin/env bash
# daihon-check: gekidan-build-info/s1-c2
# def-hash: sha256:8dae9cfef15a2627d91d74c0f66371ce6d5646d746e4244edc7fdfe2ab513d19
# gekidan build-info が GEKIDAN_BUILD_SOURCE の写しを、時刻は見ずに中身で比べるかを確かめる。
set -u

for t in jq git perl; do
  if ! command -v "${t}" >/dev/null 2>&1; then
    echo "${t} が無いので、この環境では確かめられない"
    exit 77
  fi
done

G="$(scripts/tools-dir.sh)/gekidan"
if [ ! -x "${G}" ]; then
  echo "NG: gekidan の実行ファイルが無い（${G}）"
  exit 1
fi

out0="$("${G}" build-info --json 2>&1)"; code0=$?
if [ "${code0}" -ne 0 ]; then
  echo "NG: gekidan build-info --json の終了コードが ${code0}（出力: $(printf '%s' "${out0}" | head -n 1)）"
  exit 1
fi
S="$(printf '%s' "${out0}" | jq -r .source 2>/dev/null)"
if [ -z "${S}" ] || [ "${S}" = "null" ] || [ ! -d "${S}" ]; then
  echo "NG: build-info --json の source からソースのフォルダが得られない（${S}）"
  exit 1
fi

D="$(mktemp -d)"
trap 'rm -rf "${D}"' EXIT
mkdir -p "${D}/src"

# git が無視していないファイルだけを写す
list="${D}/files.lst"
if ! git -C "${S}" ls-files -co --exclude-standard -z > "${list}"; then
  echo "NG: git -C \"\$S\" ls-files が失敗した"
  exit 1
fi
while IFS= read -r -d '' f; do
  [ -f "${S}/${f}" ] || continue
  mkdir -p "${D}/src/$(dirname "${f}")"
  cp -p "${S}/${f}" "${D}/src/${f}" || { echo "NG: ${f} を写せない"; exit 1; }
done < "${list}"

fail=0
run_one() { # $1 = 回, $2 = 場所, $3 = 期待する source_check
  local n="$1" src="$2" want="$3" out code got
  out="$(GEKIDAN_BUILD_SOURCE="${src}" "${G}" build-info --json 2>/dev/null)"; code=$?
  last_out="${out}"
  if [ "${code}" -ne 0 ]; then
    echo "NG: ${n} 回目の build-info --json の終了コードが ${code}"
    fail=1
    return
  fi
  got="$(printf '%s' "${out}" | jq -r '.source_check' 2>/dev/null)"
  if [ "${got}" != "${want}" ]; then
    echo "NG: ${n} 回目の source_check が ${got}（期待は ${want}）"
    fail=1
  fi
}

# 1 回目: 写したまま
run_one 1 "${D}/src" same

# 2 回目: 全部のファイルの時刻を 1 日先にする
find "${D}/src" -type f -exec perl -e '$t = time + 86400; utime $t, $t, @ARGV or exit 1' {} +
run_one 2 "${D}/src" same

# 3 回目: .rs のファイルを 1 つ選んで末尾に 1 行足す
rs="$(find "${D}/src" -type f -name '*.rs' | LC_ALL=C sort | head -n 1)"
if [ -z "${rs}" ]; then
  echo "NG: 写したソースに .rs のファイルが無い"
  exit 1
fi
cp -p "${rs}" "${D}/orig.rs"
printf '// changed\n' >> "${rs}"
run_one 3 "${D}/src" different

# 4 回目: 足した 1 行を消す（元の中身に戻す）
cat "${D}/orig.rs" > "${rs}"
run_one 4 "${D}/src" same

# 5 回目: 無い場所
last_out=""
run_one 5 "${D}/none" unknown
if [ -n "${last_out}" ]; then
  if ! printf '%s' "${last_out}" | jq -e 'has("source_hash_now") and .source_hash_now == null' >/dev/null 2>&1; then
    echo "NG: 5 回目の source_hash_now が null でない"
    fail=1
  fi
fi

[ "${fail}" -eq 0 ] || exit 1
exit 0
