#!/usr/bin/env bash
# daihon-check: browser-view/s1-c16
# def-hash: sha256:9a0cf062f118a6aada3859d8d82e29e460c770ee4b5dc854bc99a41652068400
# 見本の done-notify の人の確認 s2-c2 に steps と ok を足してから validate と view --out を走らせ、
# 見出し・すること・こうなれば OK がカードに出て、コマンドと ID が閉じた「くわしく」の中にだけあるかを確かめる。
set -u

export PATH="${HOME}/Gekidan/.tools/bin:${HOME}/Gekidan/.tools/node/bin:${HOME}/.cargo/bin:${PATH}"

fail() { echo "FAIL: $*" >&2; exit 1; }

command -v daihon >/dev/null 2>&1 || { echo "daihon が無い" >&2; exit 77; }
command -v git >/dev/null 2>&1 || { echo "git が無い" >&2; exit 77; }
command -v perl >/dev/null 2>&1 || { echo "perl が無い" >&2; exit 77; }

src="${HOME}/Gekidan/Daihon/examples/v2"
[ -d "${src}" ] || { echo "見本 ${src} が無い" >&2; exit 77; }

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT
w="${d}/try-view-title"
cp -R "${src}" "${w}" || fail "見本を写せない"
cd "${w}" || fail "cd できない"
git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base || fail "git commit が落ちた"

f="daihon/scenarios/done-notify.md"

# 1. grep -A3 で s2-c2 に title の補助行があること
g="$(grep -A3 's2-c2:' "${f}")" || fail "grep で s2-c2 が見つからない"
echo "${g}"
title="$(printf '%s\n' "${g}" | perl -ne 'if (/^\s+-\s+title:\s*(.+?)\s*$/) { print $1; exit }')"
[ -n "${title}" ] || fail "見本の s2-c2 に title の補助行（見出し）が無い"

# 足す前の validate の件数（「足す前と同じ」の比べる相手）
before="$(daihon validate 2>&1)"
before_sum="$(printf '%s\n' "${before}" | grep -Eo 'エラー [0-9]+ 件、警告 [0-9]+ 件' | tail -n 1)"

# 2. steps と ok を足す
perl -0pi -e 's/(s2-c2: [^\n]*\n)/${1}  - steps: 失敗するコマンドを見張る, 通知センターを開く\n  - ok: 題名と本文に、失敗と終了コードが読める大きさで出ている\n/' "${f}" || fail "perl が落ちた"

# 3. validate はエラー 0 件・警告 2 件（足す前と同じ）
out="$(daihon validate 2>&1)"
vrc=$?
echo "${out}"
sum="$(printf '%s\n' "${out}" | grep -Eo 'エラー [0-9]+ 件、警告 [0-9]+ 件' | tail -n 1)"
[ "${sum}" = "エラー 0 件、警告 2 件" ] || fail "足したあとの daihon validate が「エラー 0 件、警告 2 件」ではない（実際: ${sum:-件数の行なし}、終了コード ${vrc}）"
[ "${before_sum}" = "${sum}" ] || fail "足す前の validate（${before_sum}）と件数が違う（${sum}）"

# 4. view --out
daihon view --out view.html || fail "daihon view --out が落ちた"
[ -s view.html ] || fail "view.html が無い"

TITLE="${title}" perl -CSD -Mutf8 -e '
use strict; use warnings;
binmode STDERR, ":utf8";
my $title = $ENV{TITLE}; utf8::decode($title);
local $/; open my $fh, "<:utf8", "view.html" or die; my $h = <$fh>;
sub bad { print STDERR "FAIL: $_[0]\n"; exit 1 }
sub txt { my $s = shift; $s =~ s/<[^>]*>//g; $s =~ s/&lt;/</g; $s =~ s/&gt;/>/g; $s =~ s/&quot;/"/g; $s =~ s/&#39;/\x27/g; $s =~ s/&nbsp;/ /g; $s =~ s/&amp;/&/g; return $s }
my $okt = "題名と本文に、失敗と終了コードが読める大きさで出ている";
my @steps = ("失敗するコマンドを見張る", "通知センターを開く");
my $cmd = "sample-cli watch demo -- false";
my $s = index($h, "あなたがやること"); bad("「あなたがやること」が無い") if $s < 0;
my $e = index($h, "<h2", $s); $e = length($h) if $e < 0;
my $okpos = -1;
# 「あなたがやること」の中で、こうなれば OK の文が出る位置（タグの外の文字として）
while ($h =~ /\Q$okt\E/g) { my $p = $-[0]; if ($p > $s && $p < $e) { $okpos = $p; last } }
bad("「あなたがやること」に s2-c2 のこうなれば OK の 1 行が無い") if $okpos < 0;
# こうなれば OK の文を囲む要素を内側から外側へ並べる
my %void = map { $_ => 1 } qw(br img input meta hr wbr link area base col embed source track param);
pos($h) = undef;
my @stack; my @anc;
while ($h =~ /<(\/?)([a-zA-Z][a-zA-Z0-9]*)\b[^>]*?(\/?)>/g) {
  my ($close, $tag, $selfc, $st, $en) = ($1, lc $2, $3, $-[0], $+[0]);
  if ($st > $okpos && !@anc) { @anc = map { { %$_ } } reverse @stack; }
  next if $void{$tag} || $selfc;
  if ($close) {
    for (my $i = $#stack; $i >= 0; $i--) {
      if ($stack[$i]{tag} eq $tag) {
        for my $a (@anc) { $a->{end} = $en if $a->{start} == $stack[$i]{start} && !defined $a->{end} }
        splice(@stack, $i); last;
      }
    }
  } else { push @stack, { tag => $tag, start => $st }; }
}
my $card;
for my $a (@anc) {
  next unless defined $a->{end};
  my $c = substr($h, $a->{start}, $a->{end} - $a->{start});
  if (index(txt($c), $title) >= 0 && $c =~ /<details\b/i) { $card = $c; last }
}
bad("こうなれば OK の 1 行と、見出し「" . $title . "」と、「くわしく」（<details>）を 1 つにまとめたカードが「あなたがやること」に無い") unless defined $card;
bad("s2-c2 のカードが 1 枚に切り分けられない（s1-c1 の確認まで含む）") if index(txt($card), "s1-c1") >= 0;
for my $st (@steps) { bad("s2-c2 のカードに、すること「" . $st . "」が無い") if index(txt($card), $st) < 0 }
# 閉じた <details> とそれ以外に分ける
my ($inside, $outside) = ("", $card);
while ($outside =~ /<details\b([^>]*)>(.*?)<\/details>/s) {
  my ($attr, $body) = ($1, $2);
  bad("s2-c2 のカードの「くわしく」が開いた状態（open）になっている") if $attr =~ /\bopen\b/i;
  $inside .= $body . "\n";
  $outside =~ s/<details\b[^>]*>.*?<\/details>//s;
}
my $ot = txt($outside); my $it = txt($inside);
bad("s2-c2 のカードの見出し「" . $title . "」が、閉じた「くわしく」の外に出ていない") if index($ot, $title) < 0;
for my $st (@steps) { bad("すること「" . $st . "」が、閉じた「くわしく」の外に出ていない") if index($ot, $st) < 0 }
bad("こうなれば OK の 1 行が、閉じた「くわしく」の外に出ていない") if index($ot, $okt) < 0;
bad("コマンド「" . $cmd . "」が「くわしく」の外にも出ている") if index($ot, $cmd) >= 0;
bad("ID の s2-c2 が「くわしく」の外にも出ている") if index($ot, "s2-c2") >= 0;
bad("コマンド「" . $cmd . "」が閉じた「くわしく」の中に無い") if index($it, $cmd) < 0;
bad("ID の s2-c2 が閉じた「くわしく」の中に無い") if index($it, "s2-c2") < 0;
exit 0;
' || exit 1

echo "OK: s2-c2 の見出し（${title}）・すること 2 手・こうなれば OK がカードに出て、コマンドと ID は閉じた「くわしく」の中にだけある。validate は ${sum}"
exit 0
