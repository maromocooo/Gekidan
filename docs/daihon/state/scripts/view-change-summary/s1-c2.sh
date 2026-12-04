#!/usr/bin/env bash
# daihon-check: view-change-summary/s1-c2
# def-hash: sha256:767d0a785b6314ed61737c3ff06726fb9394687d2d6112c0958779ab03ea9144
# s1-c1 の手順のあと、何が変わったかの 1 行を書かずにチェックを 1 つ変えると、
# 「前回見たときからの変更」の session-start の項目は「確認 1 個を変更」だけになり、
# 前の回の 1 行は出ず、s1-c3 は閉じた <details> の中にだけあるかを確かめる。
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
f=daihon/scenarios/session-start.md

# --- 前提: s1-c1 の手順（「続けて」の前の回） ---
git init -q && git add -A \
  && git -c user.name=kantoku -c user.email=kantoku@example.invalid commit -qm base || { echo "git の準備に失敗"; exit 1; }
daihon view --out v0.html --visit-gap 2s || { echo "daihon view (v0) が失敗"; exit 1; }
# 見た回を分けるため visit-gap より長く待つ（手順どおり）
sleep 3
perl -pi -e 's/出力の行に/出力の 1 行目に/' "${f}" || exit 1
perl -0pi -e 's/(  - covers: r3\n)/$1- [auto] s1-c4: 続けて \x60sample-cli list\x60 をもう一度実行する → 1 回目と同じ並びで出る\n  - covers: r3\n/' "${f}" || exit 1
printf '\n## 変更の要約\n- 2026-12-04: 一覧の並びの確認を足し、名前の出る場所を 1 行目に絞った\n' >> "${f}" || exit 1
daihon view --out v1.html --visit-gap 2s || { echo "daihon view (v1) が失敗"; exit 1; }
sed -e 's/<[^>]*>/ /g' v1.html > v1.txt || exit 1

# --- このチェックの手順 ---
sleep 3
perl -pi -e 's/作成日時が出て/作成日時と名前が出て/' "${f}" || exit 1
daihon view --out v2.html --visit-gap 2s || { echo "daihon view (v2) が失敗"; exit 1; }
sed -e 's/<[^>]*>/ /g' v2.html > v2.txt || exit 1

# 欄は v2.html の見出し「前回見たときからの変更」から次の <h2> まで。
# 項目は class に change を持つ要素ごとに分ける。テキストは v2.txt と同じくタグを空白に置き換えて読む。
perl -0777 -ne '
  my $html = $_;
  my $sec;
  if ($html =~ m{<h2[^>]*>\s*前回見たときからの変更(.*?)(?=<h2[\s>]|\z)}s) { $sec = $1; }
  unless (defined $sec) { print "NG: 「前回見たときからの変更」の欄がない\n"; exit 1; }
  my $ok = 1;

  # 欄全体に、前の回に書いた 1 行が出ない
  (my $sec_ns = $sec) =~ s/<[^>]*>/ /g;
  $sec_ns =~ s/\s+//g;
  if (index($sec_ns, "一覧の並びの確認を足し") >= 0) { print "NG: 欄に前の回の「一覧の並びの確認を足し」の行が出ている\n"; $ok = 0; }
  else { print "OK: 欄に「一覧の並びの確認を足し」の行は出ない\n"; }

  my @parts = split /(?=<(?:div|details|li|section|article)\b[^>]*class="[^"]*\bchange\b)/, $sec;
  my @items = grep { /session-start/ } @parts;
  unless (@items) { print "NG: 欄に session-start の項目がない\n"; exit 1; }
  my $item = join("", @items);
  (my $txt = $item) =~ s/<[^>]*>/ /g;
  $txt =~ s/\s+/ /g;
  (my $txt_ns = $txt) =~ s/\s+//g;

  # 項目に出るのは「確認 1 個を変更」だけ（追加・消した の件数や、ほかの 1 行は出ない）
  if (index($txt_ns, "確認1個を変更") >= 0) { print "OK: 項目に「確認 1 個を変更」がある\n"; }
  else { print "NG: 項目に「確認 1 個を変更」がない\n"; $ok = 0; }
  for my $bad ("個を追加", "個を消した") {
    if (index($txt_ns, $bad) >= 0) { print "NG: 項目に「${bad}」の件数も出ている\n"; $ok = 0; }
  }
  print "項目の文字: ${txt}\n" unless $ok;

  # 欄の中の s1-c3 は、session-start の項目の閉じた <details>（open なし）の中で、<summary> の外にだけある
  my $seen = 0;
  my @stack;
  my $off = 0; my @ranges;
  for my $p (@parts) { push @ranges, [$off, $off + length($p), ($p =~ /session-start/ ? 1 : 0)]; $off += length($p); }
  while ($sec =~ m{(<details\b[^>]*>)|(</details\s*>)|(<summary\b[^>]*>)|(</summary\s*>)|(?<![\w-])(s1-c3)(?![\w-])}g) {
    my $at = $-[0];
    if (defined $1) { my $t = $1; push @stack, { closed => ($t =~ /\bopen\b/ ? 0 : 1), insum => 0 }; }
    elsif (defined $2) { pop @stack; }
    elsif (defined $3) { $stack[-1]{insum} = 1 if @stack; }
    elsif (defined $4) { $stack[-1]{insum} = 0 if @stack; }
    elsif (defined $5) {
      my $hidden = grep { $_->{closed} && !$_->{insum} } @stack;
      my ($r) = grep { $at >= $_->[0] && $at < $_->[1] } @ranges;
      my $in_item = $r ? $r->[2] : 0;
      if ($hidden && $in_item) { $seen++; }
      else { print "NG: 欄で s1-c3 が閉じた <details> の外（または session-start の項目の外）に出ている\n"; $ok = 0; }
    }
  }
  if ($seen > 0) { print "OK: s1-c3 は session-start の項目の閉じた <details> の中にある\n"; }
  else { print "NG: s1-c3 が session-start の項目の閉じた <details> の中にない\n"; $ok = 0; }
  exit($ok ? 0 : 1);
' v2.html
rc=$?
if [ "${rc}" -ne 0 ]; then
  echo "--- v2.txt の該当付近 ---"
  grep -n -A3 '前回見たときからの変更' v2.txt | head -n 8
  exit 1
fi
exit 0
