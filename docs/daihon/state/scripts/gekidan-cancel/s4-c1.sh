#!/usr/bin/env bash
# daihon-check: gekidan-cancel/s4-c1
# def-hash: sha256:e65fce892186ba43aa5c861c14d178312b8a06c0fa814eb9dfb8052b1e6266cc
# gekidan --help に cancel の口（--session・--held）が出て、2 つの README に gekidan cancel の説明があり、
# Quick start の最初のコードブロック（scripts/build-tools.sh を含む）が 896c60b と同じで、
# README.md のコードブロックの外にひらがな・カタカナ（U+3040〜U+30FF）が無いことを確かめる。
# gekidan は自分用の置き場（.tmp/gekidan-target）でビルドする。
set -u

for c in perl git cargo; do
  if ! command -v "${c}" >/dev/null 2>&1; then
    echo "${c} が見つからないので確かめられない"
    exit 77
  fi
done
if ! git cat-file -e "896c60b^{commit}" 2>/dev/null; then
  echo "NG: commit 896c60b が見つからない"
  exit 1
fi

ROOT="$(pwd)"
d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT
D="${d}"

fail=0

# 準備 G のうち gekidan のビルドまで（置き場は自分用の .tmp/gekidan-target）
export CARGO_TARGET_DIR="${ROOT}/.tmp/gekidan-target"
if ! scripts/build-gekidan.sh > "${d}/build.log" 2>&1; then
  tail -n 5 "${d}/build.log"
  echo "NG: scripts/build-gekidan.sh が失敗した"
  exit 1
fi
G="$(scripts/tools-dir.sh)/gekidan"
if [ ! -x "${G}" ]; then
  echo "NG: gekidan ができていない（${G}）"
  exit 1
fi

# 使い方の表示
"${G}" --help > "${D}/help.txt" 2>"${D}/help.err"
if grep -- 'cancel' "${D}/help.txt" | grep -- '--session' | grep -q -- '--held'; then
  :
elif grep -- 'cancel' "${D}/help.txt" | grep -q -- '--session' \
  && grep -- 'cancel' "${D}/help.txt" | grep -q -- '--held'; then
  :
else
  echo "NG: gekidan --help に cancel と --session と --held を含む行が無い"
  fail=1
fi

cat > "${d}/lib.pl" <<'PERL'
use strict; use warnings;
binmode STDIN, ':encoding(UTF-8)'; binmode STDOUT, ':encoding(UTF-8)';
my $mode = shift @ARGV;
my @lines = <STDIN>;
if ($mode eq 'block') {
  # scripts/build-tools.sh を含む最初のフェンスのコードブロックの中身
  my ($in, @buf) = (0);
  for my $l (@lines) {
    if ($l =~ /^\s*```/) {
      if ($in) {
        if (grep { /scripts\/build-tools\.sh/ } @buf) { print @buf; exit 0; }
        $in = 0; @buf = ();
      } else { $in = 1; @buf = (); }
      next;
    }
    push @buf, $l if $in;
  }
  exit 3;
} elsif ($mode eq 'section') {
  # `gekidan cancel` を含む見出しの節（コードブロックも含む）をまとめて出す
  my ($in, @sec, @out) = (0);
  my $flush = sub { my $t = join('', @sec); push @out, $t if @sec && $t =~ /gekidan cancel/; @sec = (); };
  for my $l (@lines) {
    if ($l =~ /^\s*```/) { $in = !$in; push @sec, $l; next; }
    if (!$in && $l =~ /^#{1,6} /) { $flush->(); push @sec, $l; next; }
    push @sec, $l;
  }
  $flush->();
  print join('', @out);
  exit(@out ? 0 : 3);
} elsif ($mode eq 'kana') {
  # grep -nP '[\x{3040}-\x{30FF}]' をコードブロックの外の行に当てる
  my $in = 0; my $n = 0;
  for my $i (0..$#lines) {
    my $l = $lines[$i];
    if ($l =~ /^\s*```/) { $in = !$in; next; }
    next if $in;
    if ($l =~ /[\x{3040}-\x{30FF}]/) { chomp $l; print(($i+1) . ":" . $l . "\n"); $n++; }
  }
  exit($n ? 1 : 0);
}
PERL

for f in README.md README.ja.md; do
  if [ ! -f "${f}" ]; then
    echo "NG: ${f} が無い"; fail=1; continue
  fi

  # 語がある
  miss=""
  for k in "gekidan cancel" "--session" "--held" "not_cancelled" "running"; do
    grep -qF -- "${k}" "${f}" || miss="${miss} ${k}"
  done
  if [ -n "${miss}" ]; then
    echo "NG: ${f} に無い語がある:${miss}"; fail=1
  fi

  # 終了コード 0・2・3 の意味と、Sakka が書いた行は台本に残ること（gekidan cancel の節の中で）
  if ! perl "${d}/lib.pl" section < "${f}" > "${d}/sec.txt"; then
    echo "NG: ${f} に gekidan cancel を含む節が無い"; fail=1
  else
    if [ "${f}" = README.md ]; then
      exit_re='[Ee]xit'
      sakka_re='Sakka.*(remain|stay|kept|keep|left|untouched|not (removed|deleted|reverted))|(remain|stay|kept|keep|left|untouched).*Sakka'
    else
      exit_re='終了コード'
      sakka_re='Sakka.*残|残.*Sakka'
    fi
    if ! grep -qE -- "${exit_re}" "${d}/sec.txt"; then
      echo "NG: ${f} の gekidan cancel の節に終了コードの説明が無い"; fail=1
    fi
    for n in 0 2 3; do
      if ! grep -E -- "${exit_re}|^[[:space:]]*[-*|]" "${d}/sec.txt" | grep -qE -- "(^|[^0-9A-Za-z_.])${n}([^0-9A-Za-z_.]|$)"; then
        echo "NG: ${f} の gekidan cancel の節に終了コード ${n} の意味が無い"; fail=1
      fi
    done
    if ! grep -qE -- "${sakka_re}" "${d}/sec.txt"; then
      echo "NG: ${f} の gekidan cancel の節に、Sakka が書いた行は台本に残ることが書いていない"; fail=1
    fi
  fi

  # Quick start の最初のコードブロックを 896c60b と比べる
  if ! git show "896c60b:${f}" > "${d}/old.md" 2>/dev/null; then
    echo "NG: 896c60b に ${f} が無い"; fail=1; continue
  fi
  if ! perl "${d}/lib.pl" block < "${d}/old.md" > "${d}/old.blk"; then
    echo "NG: 896c60b の ${f} に scripts/build-tools.sh を含むコードブロックが無い"; fail=1; continue
  fi
  if ! perl "${d}/lib.pl" block < "${f}" > "${d}/new.blk"; then
    echo "NG: 今の ${f} に scripts/build-tools.sh を含むコードブロックが無い"; fail=1; continue
  fi
  if ! cmp -s "${d}/old.blk" "${d}/new.blk"; then
    echo "NG: ${f} の scripts/build-tools.sh を含む最初のコードブロックが 896c60b と違う"; fail=1
  fi
done

# README.md のコードブロックの外にひらがな・カタカナが無い
if [ -f README.md ]; then
  if ! perl "${d}/lib.pl" kana < README.md > "${d}/kana.txt"; then
    echo "NG: README.md のコードブロックの外にひらがなかカタカナがある: $(head -n 3 "${d}/kana.txt" | tr '\n' ' ' | cut -c1-300)"; fail=1
  fi
fi

if [ "${fail}" -ne 0 ]; then exit 1; fi
echo "OK: gekidan --help に cancel の口があり、2 つの README に gekidan cancel の説明があり、Quick start のコードブロックは 896c60b と同じで、README.md のコードブロックの外にかなは無い"
exit 0
