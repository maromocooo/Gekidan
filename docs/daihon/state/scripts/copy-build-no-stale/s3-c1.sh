#!/usr/bin/env bash
# daihon-check: copy-build-no-stale/s3-c1
# def-hash: sha256:0983fa502ffbe32114427144e389f5c89ee7788a8d734696a7fcac98e3447147
# Kantoku/README.md に、写し（snapshot / copy）の中のビルドやテストについて
#  (a) 写しの中で作った生成物は写しが消えたあと作業中のフォルダのビルドの置き場に残らない
#  (b) 作業中のフォルダですでにビルドしたものは写しの中でも作り直さずに使える
# の 2 つが書いてあるかを、文ごとの言い回しで確かめる。
set -u

readme="Kantoku/README.md"
if [ ! -f "${readme}" ]; then
  echo "README が見つからない: ${readme}"
  exit 1
fi
command -v perl >/dev/null 2>&1 || { echo "perl がない"; exit 77; }

perl -0777 -ne '
  my $t = $_;
  my @s = split /(?<=[.!?。])\s+|\n\s*\n|\n\s*[-*]\s+/, $t;
  my ($a, $b) = (0, 0);
  for my $x (@s) {
    my $l = lc $x;
    my $copy  = ($l =~ /\b(copy|copies|snapshot|snapshots)\b/ || $x =~ /写し/);
    my $build = ($l =~ /build|built|artifact|compil|target|cargo|binar/ || $x =~ /ビルド|生成物/);
    next unless $copy && $build;
    # (a) 写しの生成物が作業中のフォルダに残らない
    if ($l =~ /not (be )?left|never left|not leave|never leave|leave(s)? nothing|left behind|(not|never|no longer) remain|(don.t|doesn.t|do not|does not) remain|not (be )?kept|(not|never) stay|stay(s)? (out|in the copy|inside the copy|with the copy)|(removed|deleted|discarded|go(es)? away) (with|along with|together with) the copy|(not|never) reach|no stale|separate (build|target|cargo)|own (build|target)|per.copy (build|target)/
        || $x =~ /残らない|残さない|持ち込まない|混ざらない|分かれ/) {
      $a = 1; print "A: $x\n---\n";
    }
    # (b) 作業中のフォルダですでにビルドしたものを写しで作り直さずに使える
    my $already = ($l =~ /already (been )?built|built (beforehand|before|earlier|already)|built in the working folder|existing (build|binar|artifact)|prebuilt|pre-built|target\/release/ || $x =~ /すでにビルド|ビルド済み|既にビルド/);
    my $reuse   = ($l =~ /reus|re-us|without (being )?rebuil|not (be )?rebuilt|no rebuild|(isn.t|aren.t|is not|are not|never) rebuilt|need(s)? no rebuild|used as is|(can|may) (still )?(be )?use|still usable|usable|available/ || $x =~ /作り直さ|そのまま使|使える/);
    if ($already && $reuse) { $b = 1; print "B: $x\n---\n"; }
  }
  print "(a) 写しの生成物が作業中のフォルダに残らない: ", ($a ? "書いてある" : "見つからない"), "\n";
  print "(b) 作業中のフォルダのビルド済みを写しで作り直さず使える: ", ($b ? "書いてある" : "見つからない"), "\n";
  exit(($a && $b) ? 0 : 1);
' "${readme}"
code=$?
if [ "${code}" -eq 0 ]; then
  echo "通った"
  exit 0
fi
echo "落ちた（終了コード ${code}）"
exit 1
