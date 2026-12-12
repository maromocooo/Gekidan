#!/usr/bin/env bash
# daihon-check: browser-view/s1-c12
# def-hash: sha256:bf6bf9b2c3c0e0c4a52c7e631ae4b692c2b891ac9b42afab4d08182484a8ffde
# Daihon/src の `daihon view` の処理が daihon-core の公開関数を呼ぶだけで、
# HTML の組み立ても状態の書き込みも合言葉の確かめも CLI 側に無いことを、ソースを読んで確かめる。
set -u

main="Daihon/src/main.rs"
vc="Daihon/src/viewcmd.rs"
core="Daihon/crates/daihon-core/src"
fail=0
ng() { echo "NG: $*"; fail=1; }

for f in "${main}" "${vc}" "${core}/lib.rs" "${core}/page.rs" "${core}/viewserve.rs"; do
  [ -f "${f}" ] || { echo "NG: ${f} が無い"; exit 1; }
done

d="$(mktemp -d)"; trap 'rm -rf "${d}"' EXIT

# cmd_view の本体を取り出す
awk '/^fn cmd_view\(/{p=1} p{print} p&&/^}/{exit}' "${main}" > "${d}/cmd_view.rs"
[ -s "${d}/cmd_view.rs" ] || ng "main.rs に cmd_view が無い"
grep -Eq 'Commands::View[^=]*=>[[:space:]]*cmd_view\(' "${main}" || ng "daihon view が cmd_view に渡されていない"

# cmd_view は viewcmd を呼ぶだけ
for fn in serve write_out build; do
  grep -q "viewcmd::${fn}(" "${d}/cmd_view.rs" || ng "cmd_view が viewcmd::${fn} を呼んでいない"
done

# 行コメントを除いた CLI 側のコード（viewcmd.rs と cmd_view）
sed -e 's#^[[:space:]]*//.*$##' "${vc}" "${d}/cmd_view.rs" > "${d}/cli.rs"

# ページの組み立て・合言葉・記録は daihon-core の関数を呼ぶ
grep -q 'daihon_core::page::build_page(' "${d}/cli.rs" || ng "viewcmd がページの組み立てに daihon_core::page::build_page を呼んでいない"
grep -q 'daihon_core::viewserve::handle_request(' "${d}/cli.rs" || ng "viewcmd が要求の処理（合言葉の確かめ・記録）に daihon_core::viewserve::handle_request を呼んでいない"
grep -q 'daihon_core::viewserve::new_page_token(' "${d}/cli.rs" || ng "viewcmd が合言葉を daihon_core::viewserve::new_page_token で作っていない"

# それらが daihon-core の公開された関数である
grep -q '^pub mod page;' "${core}/lib.rs" || ng "daihon-core の page モジュールが公開されていない"
grep -q '^pub mod viewserve;' "${core}/lib.rs" || ng "daihon-core の viewserve モジュールが公開されていない"
grep -q '^pub fn build_page(' "${core}/page.rs" || ng "daihon-core に公開の build_page が無い"
grep -q '^pub fn handle_request(' "${core}/viewserve.rs" || ng "daihon-core に公開の handle_request が無い"
grep -q '^pub fn new_page_token(' "${core}/viewserve.rs" || ng "daihon-core に公開の new_page_token が無い"
# viewcmd が呼ぶ daihon_core のほかの関数も公開されている
grep -q 'page_from_root(' "${d}/cli.rs" && { grep -q '^pub fn page_from_root(' "${core}/page.rs" || ng "page_from_root が公開されていない"; }

# 合言葉の確かめと記録の書き込みは handle_request（daihon-core）の中にある
awk '/^pub fn handle_request\(/{p=1} p{print} p&&/^}/{exit}' "${core}/viewserve.rs" > "${d}/handle.rs"
grep -q 'verify_page_token(' "${d}/handle.rs" || ng "daihon-core の handle_request が合言葉を確かめていない"
grep -Eq 'apply_record[a-z_]*\(' "${d}/handle.rs" || ng "daihon-core の handle_request が記録を書き込んでいない"

# CLI 側に HTML の組み立てが無い
if grep -Einq '<(!doctype|html|head|body|div|span|section|article|header|footer|main|nav|button|form|input|script|style|dialog|details|summary|table|thead|tbody|tr|td|th|ul|ol|li|h[1-6]|p|a|meta|link|title|br)([[:space:]>/]|$)|&lt;|&gt;|&amp;' "${d}/cli.rs"; then
  ng "CLI 側（viewcmd.rs か cmd_view）に HTML を組み立てる文字列がある: $(grep -Ein '<(!doctype|html|div|span|button|form|script|style|dialog|details|li|p|a)([[:space:]>/]|$)|&lt;|&amp;' "${d}/cli.rs" | head -1)"
fi

# CLI 側に合言葉の確かめが無い
if grep -Eq 'verify_page_token|token[[:space:]]*==|==[[:space:]]*[a-z_.]*token' "${d}/cli.rs"; then
  ng "CLI 側に合言葉を確かめる処理がある"
fi

# CLI 側に状態の書き込みが無い
if grep -Eq 'state/|approvals|findings|apply_record|daihon_core::(state|record|statelock)|serde_json|OpenOptions|create_dir|fs::rename|fs::copy|File::create' "${d}/cli.rs"; then
  ng "CLI 側に状態を書き込む処理がある: $(grep -En 'state/|approvals|findings|apply_record|daihon_core::(state|record|statelock)|serde_json|OpenOptions|create_dir|fs::rename|fs::copy|File::create' "${d}/cli.rs" | head -1)"
fi
# ファイルへの書き込みは --out の先に HTML を書き出す 1 か所だけ
grep -n 'fs::write' "${d}/cli.rs" | grep -v 'fs::write(out, html)' > "${d}/writes.txt"
if [ -s "${d}/writes.txt" ]; then
  ng "CLI 側に --out の書き出し以外のファイル書き込みがある: $(head -1 "${d}/writes.txt")"
fi

exit "${fail}"
