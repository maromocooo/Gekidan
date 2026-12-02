#!/usr/bin/env bash
# daihon-check: browser-view/s1-c12
# def-hash: sha256:4f5ba50997c98f3fa07d2c298d0c3c1662ebcf9bc33a462f045f9a7a50f3fd74
# 確かめること: Daihon/src の `daihon view` の処理は、ページの組み立て・合言葉の確かめ・記録の書き込みを
# daihon-core の公開された関数を呼ぶだけで済ませ、CLI 側に HTML の組み立ても状態の書き込みも無い。
# カレントディレクトリはリポジトリ（Gekidan）のルート。0 = 通った / 77 = 実行できない / それ以外 = 落ちた。
set -u

SRC="Daihon/src"
CORE="Daihon/crates/daihon-core/src"
if [ ! -d "$SRC" ] || [ ! -d "$CORE" ]; then
  echo "SKIP: $SRC か $CORE が無い"
  exit 77
fi

TMP="$(mktemp -d "${TMPDIR:-/tmp}/s1-c12.XXXXXX")"
trap 'rm -rf "$TMP"' EXIT
fail=0
FAIL() { echo "FAIL: $*"; fail=1; }

# コメントとテストを除いた中身にする（文字列の中の http:// は残す）
strip() {
  awk '/^[[:space:]]*#\[cfg\(test\)\]/{exit} {print}' "$1" \
    | sed -E 's#^[[:space:]]*//.*$##; s#[[:space:]]//.*$##'
}

# 1) `daihon view` の処理を集める
#    - ファイル名に view を含む Daihon/src 下のファイル（tui は別の画面なので除く）
#    - main.rs で Commands::View から呼ぶ関数の本体
VIEW="$TMP/view.rs"
: > "$VIEW"
while IFS= read -r f; do
  strip "$f" >> "$VIEW"
done < <(find "$SRC" -type f -name '*.rs' -path '*view*' ! -path "$SRC/tui/*" | sort)

handler="$(grep -E 'Commands::View' "$SRC/main.rs" | grep -oE '=>[[:space:]]*[A-Za-z_][A-Za-z0-9_:]*' | head -1 | sed -E 's/=>[[:space:]]*//; s/.*:://')"
if [ -n "$handler" ]; then
  strip "$SRC/main.rs" | awk -v fn="$handler" '
    $0 ~ "fn "fn"[(<]" {on=1}
    on {print}
    on && /^}/ {exit}' >> "$VIEW"
fi
if [ ! -s "$VIEW" ]; then
  FAIL "$SRC の中に daihon view の処理が見つからない"
  exit 1
fi

# daihon-core から呼んでいる名前（daihon_core::a::b(...) と use daihon_core::{...} の両方）
CALLS="$TMP/calls.txt"
{
  grep -oE 'daihon_core::([A-Za-z_][A-Za-z0-9_]*::)*[a-z_][A-Za-z0-9_]*[[:space:]]*\(' "$VIEW" \
    | sed -E 's/[[:space:]]*\($//; s/.*:://'
  perl -0ne 'while (/use\s+daihon_core::([^;]+);/g) { my $u=$1; while ($u =~ /\b([a-z_][a-z0-9_]*)\b/g) { print "$1\n" } }' "$VIEW"
} | sort -u > "$CALLS"

is_core_pub_fn() { grep -rqE "pub[[:space:]]+fn[[:space:]]+$1[[:space:]]*[(<]" "$CORE"; }

pick() { # $1 = 名前の正規表現。daihon-core の公開関数で名前が合うものを出す
  local n
  while IFS= read -r n; do
    [ -z "$n" ] && continue
    if echo "$n" | grep -qiE "$1" && is_core_pub_fn "$n"; then echo "$n"; fi
  done < "$CALLS"
}

# 2) ページの組み立ては daihon-core の公開関数
page_fns="$(pick 'page|render|html')"
if [ -n "$page_fns" ]; then
  echo "ok: ページの組み立ては daihon-core の公開関数を呼ぶ: $(echo $page_fns)"
else
  FAIL "daihon view がページを daihon-core の公開関数で組み立てていない"
fi

# 3) 合言葉の確かめは daihon-core の公開関数
token_re='token|secret|aikotoba|passphrase|nonce|csrf'
token_fns="$(pick "$token_re|verify|auth")"
if [ -n "$token_fns" ]; then
  echo "ok: 合言葉の確かめは daihon-core の公開関数を呼ぶ: $(echo $token_fns)"
else
  FAIL "daihon view に、合言葉を確かめる daihon-core の公開関数の呼び出しが無い"
fi
# CLI 側で合言葉を自分で比べていない
if grep -nE "($token_re)" "$VIEW" | grep -vE 'daihon_core::' | grep -qE '(==|!=|\.eq\(|starts_with|ends_with|contains\()'; then
  FAIL "CLI 側で合言葉を自分で比べている:"
  grep -nE "($token_re)" "$VIEW" | grep -vE 'daihon_core::' | grep -E '(==|!=|\.eq\(|starts_with|ends_with|contains\()' | head -5
fi

# 4) 記録の書き込みは daihon-core の公開関数
record_fns="$(pick 'record|submit|post|apply|action|form|approve|finding|handle|request')"
if [ -n "$record_fns" ]; then
  echo "ok: 記録の書き込みは daihon-core の公開関数を呼ぶ: $(echo $record_fns)"
else
  FAIL "daihon view に、記録を書き込む daihon-core の公開関数の呼び出しが無い"
fi

# 5) CLI 側に HTML の組み立てが無い
html_re='<(!doctype|html|head|body|meta|title|style|script|div|span|section|article|header|nav|main|footer|details|summary|button|form|input|label|table|thead|tbody|tr|td|th|ul|ol|li|h[1-6]|p|a|br|hr|strong|em|code|pre|small)([[:space:]>/]|$)'
if grep -nEi "$html_re" "$VIEW" > "$TMP/html.txt"; then
  FAIL "CLI 側の daihon view の処理に HTML の組み立てがある:"
  head -5 "$TMP/html.txt"
else
  echo "ok: CLI 側に HTML のタグを組み立てる所は無い"
fi

# 6) CLI 側に状態の書き込みが無い
#    - 状態の型や置き場所（state/・approvals・findings など）を CLI が直接扱っていない
#    - ファイルに書く操作は、--out の書き出しと手元の見た時点（.daihon/）のほかに無い
state_re='state/|approvals|findings|serde_json|CheckRecord[[:space:]]*\{|Record[[:space:]]*\{|Finding[[:space:]]*\{|By::|Outcome::'
if grep -nE "$state_re" "$VIEW" | grep -vE 'daihon_core::[A-Za-z_:]*[a-z_][A-Za-z0-9_]*[[:space:]]*\(' > "$TMP/state.txt" && [ -s "$TMP/state.txt" ]; then
  FAIL "CLI 側の daihon view の処理が状態を直接扱っている:"
  head -5 "$TMP/state.txt"
fi
write_re='fs::write|File::create|OpenOptions|create_dir|fs::rename|remove_file|to_writer|write_all\([^)]*json'
if grep -nE "$write_re" "$VIEW" | grep -vE '\bout\b|visit|seen|\.daihon' > "$TMP/write.txt" && [ -s "$TMP/write.txt" ]; then
  FAIL "CLI 側の daihon view の処理がファイルに書いている（--out と見た時点のほか）:"
  head -5 "$TMP/write.txt"
fi
[ "$fail" -eq 0 ] && echo "ok: CLI 側に状態の書き込みは無い"

exit "$fail"
