#!/usr/bin/env bash
# daihon-check: readme-english/s3-c1
# def-hash: sha256:ff331d9ed06877d144c0ced04a77fdad1d2c85c421b7dedc65228c45dca65a65
# Kantoku とルートの README.md / README.ja.md の 4 つに、
# 「デスクトップのアプリは macOS のみで、見張りと CLI は Linux でも動く」ことが
# 一文で書いてあるかを確かめる（英語の README は同じ意味の英文）。
set -u

command -v perl >/dev/null 2>&1 || { echo "perl が無いので実行できない"; exit 77; }

fail=0

# 1 つの文（。や . ? ! で区切った中）に、全部の要素がそろっているかを見る。
# 英語: desktop app / macOS only（only on macOS, macOS-only も可）/ watcher / CLI か command-line / Linux
# 日本語: デスクトップ / macOS のみ（だけ）/ 見張り / CLI / Linux
check_one() {
  file="$1"
  lang="$2"
  perl -CSD -Mutf8 -e '
    my ($lang) = @ARGV[0];
    shift @ARGV;
    local $/;
    my $text = <>;
    my $in_code = 0;
    my @kept;
    for my $l (split /\n/, $text) {
      if ($l =~ /^\s*```/) { $in_code = !$in_code; next; }
      push @kept, $l unless $in_code;
    }
    for my $line (@kept) {
      for my $s (split /(?:。|(?<=[.!?])\s+)/, $line) {
        my $ok;
        if ($lang eq "en") {
          $ok = ($s =~ /desktop app/i)
             && ($s =~ /macOS[ -]only|only on macOS|macOS exclusively/i)
             && ($s =~ /watcher/i)
             && ($s =~ /\bCLI\b|command[- ]line/i)
             && ($s =~ /Linux/);
        } else {
          $ok = ($s =~ /デスクトップ/)
             && ($s =~ /macOS\s*(?:のみ|だけ)/)
             && ($s =~ /見張り/)
             && ($s =~ /CLI/)
             && ($s =~ /Linux/);
        }
        if ($ok) { $s =~ s/^\s+//; print "$s\n"; exit 0; }
      }
    }
    exit 1;
  ' "${lang}" "${file}"
}

for pair in "README.md:en" "README.ja.md:ja" "Kantoku/README.md:en" "Kantoku/README.ja.md:ja"; do
  f="${pair%%:*}"
  lang="${pair##*:}"
  if [ ! -f "${f}" ]; then
    echo "NG: ${f} が無い"
    fail=1
    continue
  fi
  if sentence="$(check_one "${f}" "${lang}")"; then
    echo "OK: ${f}: ${sentence}"
  else
    echo "NG: ${f} に、デスクトップのアプリは macOS のみで見張りと CLI は Linux でも動く、という一文が無い"
    fail=1
  fi
done

exit "${fail}"
