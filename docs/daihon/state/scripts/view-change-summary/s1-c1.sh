#!/usr/bin/env bash
# daihon-check: view-change-summary/s1-c1
# def-hash: sha256:f3b755ae0dd956c60191651bcd471831c17268f721afcafabc96fc5b0c119f46
# 「前回見たときからの変更」の session-start の項目が、何が変わったかの 1 行と件数で出て、
# チェックの ID は閉じた <details> の中にだけあるかを確かめる。
set -u

export PATH="${HOME}/Gekidan/.tools/bin:${HOME}/.cargo/bin:${PATH}"
src="${HOME}/Gekidan/Daihon/examples/v2"
command -v daihon >/dev/null 2>&1 || { echo "daihon がない"; exit 77; }
command -v git >/dev/null 2>&1 || { echo "git がない"; exit 77; }
command -v perl >/dev/null 2>&1 || { echo "perl がない"; exit 77; }
[ -d "${src}" ] || { echo "見本 ${src} がない"; exit 77; }

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT
w="${d}/try-summary"
cp -R "${src}" "${w}" || exit 1
cd "${w}" || exit 1

git init -q && git add -A \
  && git -c user.name=kantoku -c user.email=kantoku@example.invalid commit -qm base || { echo "git の準備に失敗"; exit 1; }
daihon view --out v0.html --visit-gap 2s || { echo "daihon view (v0) が失敗"; exit 1; }
# 前回見た回と次の回を分けるため、visit-gap より長く待つ（手順どおり）
sleep 3
f=daihon/scenarios/session-start.md
perl -pi -e 's/出力の行に/出力の 1 行目に/' "${f}" || exit 1
perl -0pi -e 's/(  - covers: r3\n)/$1- [auto] s1-c4: 続けて \x60sample-cli list\x60 をもう一度実行する → 1 回目と同じ並びで出る\n  - covers: r3\n/' "${f}" || exit 1
printf '\n## 変更の要約\n- 2026-12-04: 一覧の並びの確認を足し、名前の出る場所を 1 行目に絞った\n' >> "${f}" || exit 1
daihon view --out v1.html --visit-gap 2s || { echo "daihon view (v1) が失敗"; exit 1; }
sed -e 's/<[^>]*>/ /g' v1.html > v1.txt || exit 1

# --- v1.txt: 「前回見たときからの変更」の欄の session-start の項目 ---
# 欄は v1.html の見出しから次の <h2> まで。項目は class に change を持つ要素ごとに分ける
# （分けられなければ欄全体）。テキストは v1.txt と同じくタグを空白に置き換えて読む。
perl -0777 -ne '
  my $html = $_;
  my $sec;
  if ($html =~ m{<h2[^>]*>\s*前回見たときからの変更(.*?)(?=<h2[\s>]|\z)}s) { $sec = $1; }
  unless (defined $sec) { print "NG: 「前回見たときからの変更」の欄がない\n"; exit 1; }
  my @parts = split /(?=<(?:div|details|li|section|article)\b[^>]*class="[^"]*\bchange\b)/, $sec;
  my @items = grep { /session-start/ } @parts;
  unless (@items) { print "NG: 欄に session-start の項目がない\n"; exit 1; }
  my $item = join("", @items);
  (my $txt = $item) =~ s/<[^>]*>/ /g;
  $txt =~ s/\s+/ /g;
  my $ok = 1;
  # タグを空白に置き換えると「追加、 1」のように空白が入るので、空白を除いて比べる
  (my $txt_ns = $txt) =~ s/\s+//g;
  for my $want ("一覧の並びの確認を足し、名前の出る場所を 1 行目に絞った", "確認 1 個を追加、1 個を変更") {
    (my $want_ns = $want) =~ s/\s+//g;
    if (index($txt_ns, $want_ns) >= 0) { print "OK: 項目に「${want}」がある\n"; }
    else { print "NG: 項目に「${want}」がない\n"; $ok = 0; }
  }
  print "項目の文字: $txt\n" unless $ok;

  # --- v1.html: 欄の中の s1-c2 / s1-c4 は、その項目の閉じた <details> の中にだけある ---
  # 閉じた <details>（open 属性なし）の中で、かつその <summary> の外なら、開くまで見えない。
  my %seen = ("s1-c2" => 0, "s1-c4" => 0);
  my @stack; my $pos = 0; my $cur_in_item = 0;
  # 欄全体を走査し、どの項目の中かも追う
  my $off = 0; my @ranges;
  for my $p (@parts) { push @ranges, [$off, $off + length($p), ($p =~ /session-start/ ? 1 : 0)]; $off += length($p); }
  while ($sec =~ m{(<details\b[^>]*>)|(</details\s*>)|(<summary\b[^>]*>)|(</summary\s*>)|(?<![\w-])(s1-c[24])(?![\w-])}g) {
    my $at = $-[0];
    if (defined $1) { my $t = $1; push @stack, { closed => ($t =~ /\bopen\b/ ? 0 : 1), insum => 0 }; }
    elsif (defined $2) { pop @stack; }
    elsif (defined $3) { $stack[-1]{insum} = 1 if @stack; }
    elsif (defined $4) { $stack[-1]{insum} = 0 if @stack; }
    elsif (defined $5) {
      my $id = $5;
      my $hidden = grep { $_->{closed} && !$_->{insum} } @stack;
      my ($r) = grep { $at >= $_->[0] && $at < $_->[1] } @ranges;
      my $in_item = $r ? $r->[2] : 0;
      if ($hidden && $in_item) { $seen{$id}++; }
      else { print "NG: 欄で $id が閉じた <details> の外（または session-start の項目の外）に出ている\n"; $ok = 0; }
    }
  }
  for my $id (sort keys %seen) {
    if ($seen{$id} > 0) { print "OK: $id は session-start の項目の閉じた <details> の中にある\n"; }
    else { print "NG: $id が session-start の項目の閉じた <details> の中にない\n"; $ok = 0; }
  }
  exit($ok ? 0 : 1);
' v1.html
rc=$?
if [ "${rc}" -ne 0 ]; then
  echo "--- v1.txt の該当付近 ---"
  grep -n -A3 '前回見たときからの変更' v1.txt | head -n 8
  exit 1
fi
exit 0
