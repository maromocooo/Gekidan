#!/usr/bin/env bash
# daihon-check: browser-view/s1-c17
# def-hash: sha256:c05613cfbd26973c543f34bd4189e51cf4c4330217f1e45ee14a2f4bd4767f35
# s1-c16 と同じ try-view-title（リポジトリのルートの Daihon/examples/v2 を .tmp/ の下に写し、
# done-notify の s2-c2 に steps と ok を足したもの）で view --out を書き出し、
# session-handoff の行に 1 / 4 が添えられ、要件ごとに文・状態・確認の数が並び、要件の中に各確認の見出し・結果・根拠が出て、
# コマンド sample-cli handoff demo --target laptop と ID の s1-c1 が「手順を見る」の閉じた <details> の中にだけあるかを確かめる。
set -u

if ! command -v daihon >/dev/null 2>&1; then
  if [ -x "${HOME}/Gekidan/.tools/bin/daihon" ]; then
    PATH="${HOME}/Gekidan/.tools/bin:${PATH}"
  else
    echo "daihon が見つからないので実行できない" >&2
    exit 77
  fi
fi
command -v git >/dev/null 2>&1 || { echo "git が無いので実行できない" >&2; exit 77; }
command -v perl >/dev/null 2>&1 || { echo "perl が無いので実行できない" >&2; exit 77; }

fail() { echo "NG: $*"; exit 1; }

ROOT="$(pwd)"
[ -d "${ROOT}/Daihon/examples/v2" ] || fail "リポジトリのルートに Daihon/examples/v2 が無い"
mkdir -p "${ROOT}/.tmp" || fail ".tmp を作れない"
D="$(mktemp -d "${ROOT}/.tmp/try-view-title.XXXXXX")" || fail "一時フォルダが作れない"
trap 'rm -rf "${D}"' EXIT

GITC=(git -c user.name=kantoku-verify -c user.email=verify@example.invalid -c commit.gpgsign=false)
cp -R "${ROOT}/Daihon/examples/v2/." "${D}" || fail "見本を写せない"
cd "${D}" || fail "一時フォルダに入れない"
"${GITC[@]}" init -q && "${GITC[@]}" add -A && "${GITC[@]}" commit -qm base || fail "git init / commit に失敗した"

# s1-c16 と同じ書き換え（done-notify の s2-c2 に すること と こうなれば OK を足す）。
# daihon validate の結果は s1-c16 で確かめるので、ここでは問わない。
perl -0pi -e 's/(s2-c2: [^\n]*\n)/${1}  - steps: 失敗するコマンドを見張る, 通知センターを開く\n  - ok: 題名と本文に、失敗と終了コードが読める大きさで出ている\n/' daihon/scenarios/done-notify.md || fail "補助行を足せない"

daihon view --out view.html >/dev/null || fail "daihon view --out view.html が失敗した"
[ -s view.html ] || fail "view.html が書き出されていない"

perl -CSD -Mutf8 -e '
use strict; use warnings;
binmode STDERR, ":utf8"; binmode STDOUT, ":utf8";
sub bad { print "NG: $_[0]\n"; exit 1 }
sub slurp { local $/; open my $fh, "<:utf8", $_[0] or bad("$_[0] が読めない"); my $s = <$fh>; return $s }
sub txt {
  my $s = shift;
  $s =~ s/<script\b.*?<\/script\s*>//gsi; $s =~ s/<style\b.*?<\/style\s*>//gsi; $s =~ s/<!--.*?-->//gs;
  $s =~ s/<[^>]*>/ /g;
  $s =~ s/&lt;/</g; $s =~ s/&gt;/>/g; $s =~ s/&quot;/"/g; $s =~ s/&#39;/\x27/g; $s =~ s/&#x27;/\x27/gi; $s =~ s/&nbsp;/ /g; $s =~ s/&amp;/&/g;
  $s =~ s/\s+/ /g; return $s;
}

# 台本から session-handoff の要件の文と、各確認の見出し（title、無ければ covers の最初の要件の文）を読む
my $md = slurp("daihon/scenarios/session-handoff.md");
my %req; while ($md =~ /^- (r[0-9]+): (.+?)\s*$/mg) { $req{$1} = $2 }
for my $r (qw(r1 r2 r3)) { bad("台本の session-handoff に要件 $r が無い") unless defined $req{$r} }
my %head;
while ($md =~ /^- \[[^\]]+\] (s[0-9]+-c[0-9]+): [^\n]*\n((?:  - [^\n]*\n)*)/mg) {
  my ($id, $sub) = ($1, $2);
  my ($title) = $sub =~ /^  - title: (.+?)\s*$/m;
  my ($cov) = $sub =~ /^  - covers: (r[0-9]+)/m;
  $head{$id} = defined $title ? $title : (defined $cov ? $req{$cov} : undef);
}
for my $c (qw(s1-c1 s1-c2 s2-c1 s2-c2)) { bad("台本の session-handoff の $c の見出しが決まらない") unless defined $head{$c} }

my $h = slurp("view.html");
# 要素の木を作る（script・style・コメントの中は飛ばす）
my %void = map { $_ => 1 } qw(br img input meta hr wbr link area base col embed source track param);
my (@el, @stack);
pos($h) = 0;
while ($h =~ /\G.*?(<!--.*?-->|<(script|style)\b[^>]*>.*?<\/\2\s*>|<(\/?)([a-zA-Z][a-zA-Z0-9]*)\b([^>]*)>)/gsc) {
  next unless defined $4;
  my ($close, $tag, $attr, $st, $en) = ($3, lc $4, $5, $-[1], $+[1]);
  if ($close) {
    for (my $i = $#stack; $i >= 0; $i--) {
      my $e = $el[$stack[$i]];
      if ($e->{tag} eq $tag) { $e->{cs} = $st; $e->{end} = $en; splice(@stack, $i); last }
    }
  } else {
    next if $void{$tag} || $attr =~ /\/\s*$/;
    push @el, { tag => $tag, attr => $attr, start => $st, os => $en };
    push @stack, $#el;
  }
}
@el = grep { defined $_->{end} } @el;
sub html_of { my $e = shift; substr($h, $e->{start}, $e->{end} - $e->{start}) }
sub inner_of { my $e = shift; substr($h, $e->{os}, $e->{cs} - $e->{os}) }
sub inside { my ($a, $b) = @_; $a->{start} >= $b->{start} && $a->{end} <= $b->{end} && $a != $b }
sub len { $_[0]{end} - $_[0]{start} }
sub has { my ($t, $s) = @_; index($t, $s) >= 0 }

# session-handoff の行: ID と r1 の文をどちらも含むいちばん小さい要素
my ($row) = sort { len($a) <=> len($b) } grep { my $t = txt(html_of($_)); has($t, "session-handoff") && has($t, $req{r1}) } @el;
bad("session-handoff の行（ID と要件 r1 の文を含む要素）が見つからない") unless $row;
my @in = grep { inside($_, $row) } @el;
my $rowt = txt(html_of($row));
bad("session-handoff の行に「1 / 4」（通った確認の数と全体の数）が添えられていない") unless $rowt =~ /(?<![0-9])1 ?\/ ?4(?![0-9])/;

# 「手順を見る」の <details>
my @raw;
for my $e (@in) {
  next unless $e->{tag} eq "details";
  my ($sum) = sort { $a->{start} <=> $b->{start} } grep { $_->{tag} eq "summary" && inside($_, $e) } @in;
  next unless $sum && has(txt(html_of($sum)), "手順を見る");
  push @raw, $e;
}
bad("session-handoff の行に「手順を見る」の <details> が無い") unless @raw;

# 行の中で、手順を見るの外にコマンドと s1-c1 が無く、閉じた手順を見るの中にある
my $cmd = "sample-cli handoff demo --target laptop";
my $outside = html_of($row);
my $base = $row->{start};
for my $e (sort { $b->{start} <=> $a->{start} } grep { my $x = $_; !grep { inside($x, $_) } @raw } @raw) {
  substr($outside, $e->{start} - $base, len($e)) = " ";
}
my $ot = txt($outside);
bad("session-handoff の行で、コマンド「${cmd}」が「手順を見る」の外にも出ている") if has($ot, $cmd);
bad("session-handoff の行で、ID の s1-c1 が「手順を見る」の外にも出ている") if $ot =~ /s1-c1(?![0-9])/;
my $found_cmd = 0; my $found_id = 0;
for my $e (@raw) {
  my $t = txt(inner_of($e));
  my $hc = has($t, $cmd); my $hi = $t =~ /s1-c1(?![0-9])/;
  next unless $hc || $hi;
  bad("コマンドか s1-c1 を含む「手順を見る」が開いた状態（open）になっている") if $e->{attr} =~ /\bopen\b/i;
  $found_cmd ||= $hc; $found_id ||= $hi;
}
bad("コマンド「${cmd}」が閉じた「手順を見る」の中に無い") unless $found_cmd;
bad("ID の s1-c1 が閉じた「手順を見る」の中に無い") unless $found_id;

# 要件ごと: 要件の文・状態・確認の数
my @states = ("通った", "あなた待ち", "落ちた", "まだ");
my %want = (r1 => ["まだ", 2, [qw(s1-c1 s1-c2)]], r2 => ["落ちた", 1, [qw(s2-c1)]], r3 => ["落ちた", 2, [qw(s2-c1 s2-c2)]]);
my %hdr;
for my $r (qw(r1 r2 r3)) {
  my ($st, $n) = @{$want{$r}};
  my $cnt = qr/(?:確認 ?$n(?![0-9])|(?<![0-9])$n ?(?:個|件|つ))/;
  my ($e) = sort { len($a) <=> len($b) } grep { my $t = txt(html_of($_)); has($t, $req{$r}) && has($t, $st) && $t =~ $cnt } @in;
  bad("要件 $r の文「$req{$r}」と状態「${st}」と確認の数 $n が並んだ所が行の中に無い") unless $e;
  my $t = txt(html_of($e));
  for my $o (grep { $_ ne $st } @states) {
    next if $st eq "まだ" && $o eq "まだ";
    bad("要件 $r の状態が「${st}」ではない（「${o}」と出ている: ${t}）") if has($t, $o);
  }
  $hdr{$r} = $e;
}

# 要件の中の確認: 見出し・結果・根拠
my %res = ("s1-c1" => qr/検証待ち|まだ/, "s1-c2" => qr/通った/, "s2-c1" => qr/落ちた/, "s2-c2" => qr/まだ/);
my %ev = ("s1-c2" => ["スクリプト"], "s2-c1" => ["claude", "実機の 2 台では SAMPLE_CLI_HOME がホームの下にあり、push しても引き継ぎの記録がもう 1 台に届かない"]);
for my $r (qw(r1 r2 r3)) {
  my $hd = $hdr{$r};
  my ($box) = sort { len($a) <=> len($b) } grep { my $b = $_; inside($hd, $b) && grep { inside($_, $b) } @raw } @in;
  bad("要件 $r の中に確認（手順を見る）が無い") unless $box;
  for my $o (grep { $_ ne $r } qw(r1 r2 r3)) {
    bad("要件 $r のまとまりに要件 $o まで入っていて、要件ごとに分かれていない") if inside($hdr{$o}, $box) || $hdr{$o} == $box;
  }
  my @rr = grep { inside($_, $box) } @raw;
  for my $c (@{$want{$r}[2]}) {
    my ($d) = grep { txt(inner_of($_)) =~ /\Q$c\E(?![0-9])/ } @rr;
    bad("要件 $r の中に、$c の「手順を見る」が無い") unless $d;
    bad("要件 $r の $c の「手順を見る」が開いた状態（open）になっている") if $d->{attr} =~ /\bopen\b/i;
    # 確認のまとまり: 手順を見るの外に文字があるいちばん小さい外側の要素
    my $ck;
    for my $e (sort { len($a) <=> len($b) } grep { inside($d, $_) && inside($_, $box) || $_ == $box && inside($d, $_) } @in) {
      my $o = html_of($e); substr($o, $d->{start} - $e->{start}, len($d)) = " ";
      if (txt($o) =~ /\S/) { $ck = [$e, txt($o)]; last }
    }
    bad("要件 $r の $c の見出しと結果が見つからない") unless $ck;
    my ($ce, $ct) = @$ck;
    bad("要件 $r の $c のまとまりに、ほかの確認の「手順を見る」も入っていて、確認ごとに分かれていない") if grep { $_ != $d && inside($_, $ce) } @rr;
    bad("要件 $r の $c に、短い見出し「$head{$c}」が出ていない（${ct}）") unless has($ct, $head{$c});
    my $rest = $ct; $rest =~ s/\Q$head{$c}\E//;
    bad("要件 $r の $c に結果が出ていない（${ct}）") unless $rest =~ $res{$c};
    bad("要件 $r の $c が「通った」になっている（${ct}）") if $c ne "s1-c2" && has($rest, "通った");
    for my $x (@{$ev{$c} // []}) { bad("要件 $r の $c の根拠に「${x}」が無い（${ct}）") unless has($ct, $x) }
  }
}
print "通った: session-handoff の行に 1 / 4、要件 r1（まだ・確認 2）・r2（落ちた・確認 1）・r3（落ちた・確認 2）が並び、各確認の見出し・結果・根拠が出て、コマンドと s1-c1 は閉じた「手順を見る」の中にだけある\n";
exit 0;
' || exit 1
exit 0
