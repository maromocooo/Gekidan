#!/usr/bin/env bash
# daihon-check: manual-batch/s1-c1
# def-hash: sha256:954dcfe1b1ee22de56ed23a3841032dd4aa610906e9e204396d75cf669c68274
# v2 の見本を一時フォルダに写して kantoku manual を実行し、人の確認リストの中身を確かめる。
set -u
export PATH="${HOME}/Gekidan/.tools/bin:${HOME}/.cargo/bin:${PATH}"

src="${HOME}/Gekidan/Daihon/examples/v2"
if ! command -v kantoku >/dev/null 2>&1; then echo "kantoku が見つからない"; exit 77; fi
if [ ! -d "${src}" ]; then echo "見本 ${src} がない"; exit 77; fi

mkdir -p "${HOME}/Gekidan/.tmp"
d="$(mktemp -d "${HOME}/Gekidan/.tmp/verify-manual-batch-s1c1.XXXXXX")"
trap 'rm -rf "${d}"' EXIT

cp -R "${src}" "${d}/try-manual" || { echo "NG: 見本を写せない"; exit 1; }
cd "${d}/try-manual" || exit 1
git init -q && git add -A && git -c user.name=verify -c user.email=verify@example.invalid commit -qm base \
  || { echo "NG: git の準備に失敗"; exit 1; }

out="$(kantoku manual --root . 2>&1)"
code=$?
printf '%s\n' "${out}"
if [ "${code}" -ne 0 ]; then echo "NG: kantoku manual が終了コード ${code} で終わった"; exit 1; fi

fail=0
ng() { echo "NG: $1"; fail=1; }

printf '%s\n' "${out}" | grep -qF '人の確認リスト（2 件、仮想テストの穴 1 件）' \
  || ng "「人の確認リスト（2 件、仮想テストの穴 1 件）」が出ない"

# done-notify の節（■ done-notify から次の ■ または空行まで）
sec="$(printf '%s\n' "${out}" | awk '/^■ done-notify/{f=1;print;next} f&&(/^■ /||/^$/){f=0} f{print}')"
[ -n "${sec}" ] || ng "done-notify の節が出ない"

check_item() {
  local id="$1" reason="$2" blk
  blk="$(printf '%s\n' "${sec}" | awk -v id="${id}" '
    $0 ~ ("^  - " id " ") {f=1; print; next}
    f && /^  - / {f=0}
    f {print}')"
  if [ -z "${blk}" ]; then ng "done-notify の ${id} が並ばない"; return; fi
  printf '%s\n' "${blk}" | head -n 1 | grep -qF "理由: ${reason}" || ng "${id} の理由が「${reason}」でない"
  printf '%s\n' "${blk}" | grep -qE '^ +操作: .+' || ng "${id} に操作がない"
  printf '%s\n' "${blk}" | grep -qE '^ +期待: .+' || ng "${id} に期待がない"
  printf '%s\n' "${blk}" | grep -qE "daihon check done-notify ${id} .*--pass" || ng "${id} に daihon check … --pass のコマンドがない"
  printf '%s\n' "${blk}" | grep -qE "daihon check done-notify ${id} .*--fail" || ng "${id} に daihon check … --fail のコマンドがない"
}
check_item s1-c1 'OS のダイアログ'
check_item s2-c2 '見た目'

[ "${fail}" -eq 0 ] || exit 1
exit 0
