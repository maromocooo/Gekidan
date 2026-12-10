#!/usr/bin/env bash
# daihon-check: sakka-prompt-in-file/s3-c3
# def-hash: sha256:1a3de9e63c2497b176d2256011dd86b8210e1bdbe7918137f4eb71c3162766a7
# 8316fc6 のテストのファイルにあった項目（テストの関数・補助の関数・定数・use）を、
# 今の Sakka/tests/ の同じファイルと項目ごとに比べる。違ってよいのは、行の数はそのままで、
# 引数から読んでいた指示（"$1" など）を指示のファイル（"$(cat "$SAKKA_PROMPT_FILE")"）
# から読むように変えた行だけ。それ以外の違い（assert の削除・値の変更・#[ignore] など）は落とす。
set -u
base=8316fc6

command -v git >/dev/null 2>&1 || { echo "git が無い" >&2; exit 77; }
command -v perl >/dev/null 2>&1 || { echo "perl が無い" >&2; exit 77; }
[ -d Sakka ] || { echo "Sakka/ が無い" >&2; exit 77; }
git -C Sakka cat-file -e "${base}^{commit}" 2>/dev/null || { echo "Sakka に ${base} が無い" >&2; exit 77; }

d="$(mktemp -d)"; trap 'rm -rf "${d}"' EXIT

# 1. diff を読む（tests の下で、前からある追跡済みのファイルの変化）
if ! git -C Sakka diff --name-status "${base}" -- tests > "${d}/ns.txt"; then
  echo "NG: git -C Sakka diff ${base} -- tests が失敗した"; exit 1
fi
git -C Sakka diff "${base}" -- tests > "${d}/diff.txt" || { echo "NG: diff を読めない"; exit 1; }

fail=0
while IFS="$(printf '\t')" read -r st p1 p2; do
  [ -z "${st}" ] && continue
  case "${st}" in
    A*) ;;  # 新しく足したファイルは問わない
    M*) case "${p1}" in
          *.rs) ;;
          *) echo "NG: テストの見本（${p1}）が ${base} から変わっている"; fail=1 ;;
        esac ;;
    *) echo "NG: ${base} にあったテストのファイル（${p1}）が消えた・名前が変わった（${st}）"; fail=1 ;;
  esac
done < "${d}/ns.txt"

# 2. 前からある .rs を項目ごとに比べる
git -C Sakka ls-tree -r --name-only "${base}" -- tests | grep '\.rs$' > "${d}/oldfiles.txt"
[ -s "${d}/oldfiles.txt" ] || { echo "NG: ${base} に tests の .rs が無い"; exit 1; }
grep -q '^tests/cli.rs$' "${d}/oldfiles.txt" || { echo "NG: ${base} に tests/cli.rs が無い"; exit 1; }

cat > "${d}/cmp.pl" <<'PERL'
use strict; use warnings;
my ($oldf, $newf, $label) = @ARGV;
sub slurp { my $f = shift; open(my $h, '<', $f) or die "open $f"; local $/; my $s = <$h>; close $h; return $s; }
sub items {
  my @lines = split /\n/, shift, -1;
  my (@order, %it, @cur, $prev_attr);
  my $flush = sub {
    return unless @cur;
    my $key;
    for my $l (@cur) {
      if ($l =~ /^(?:pub(?:\([^)]*\))? )?(fn|const|static|struct|enum|type|mod|impl|macro_rules!) ?([A-Za-z_][A-Za-z0-9_]*)?/) { $key = "$1 " . ($2 // ''); last; }
      if ($l =~ /^use /) { $key = "use $l"; last; }
    }
    $key //= 'head';
    my $t = join("\n", @cur); $t =~ s/\s+\z//;
    my $k = $key; my $n = 2;
    while (exists $it{$k}) { $k = "$key#" . $n++; }
    push @order, $k; $it{$k} = $t; @cur = ();
  };
  for my $l (@lines) {
    my $start = ($l =~ /^(?:#\[|(?:pub(?:\([^)]*\))? )?(?:fn|const|static|struct|enum|type|mod|impl|use|macro_rules!)\b)/);
    if ($start && !$prev_attr) { $flush->(); }
    push @cur, $l;
    $prev_attr = ($l =~ /^#\[/) ? 1 : 0;
  }
  $flush->();
  return (\@order, \%it);
}
my $src_old = qr/"\$1"|"\$\@"|"\$\*"|"\$\{\@: -1\}"|"\$\(cat "\$SAKKA_PROMPT_FILE"\)"/;
my $src_new = qr/"\$\(cat "\$SAKKA_PROMPT_FILE"\)"/;
my ($oo, $oi) = items(slurp($oldf));
my ($no, $ni) = items(slurp($newf));
my $bad = 0; my $changed = 0;
for my $k (@$oo) {
  next if $k eq 'head';
  if (!exists $ni->{$k}) { print "NG: ${label} の前からある項目（${k}）が今のファイルに無い\n"; $bad = 1; next; }
  next if $oi->{$k} eq $ni->{$k};
  my @a = split /\n/, $oi->{$k}, -1; my @b = split /\n/, $ni->{$k}, -1;
  if (@a != @b) { print "NG: ${label} の ${k} で、行が足された・消された（" . scalar(@a) . " 行 → " . scalar(@b) . " 行）\n"; $bad = 1; next; }
  for my $i (0 .. $#a) {
    next if $a[$i] eq $b[$i];
    (my $x = $a[$i]) =~ s/$src_old/<<PROMPT>>/g;
    (my $y = $b[$i]) =~ s/$src_new/<<PROMPT>>/g;
    if ($x ne $y || $x !~ /<<PROMPT>>/) {
      print "NG: ${label} の ${k} で、指示の読み方以外が変わった: -$a[$i] / +$b[$i]\n"; $bad = 1;
    } else { $changed++; }
  }
}
print "INFO: ${label}: 指示の読み方だけ変わった行 $changed\n";
exit($bad ? 1 : 0);
PERL

while read -r f; do
  if [ ! -f "Sakka/${f}" ]; then
    echo "NG: Sakka/${f} が無い"; fail=1; continue
  fi
  safe="$(printf '%s' "${f}" | tr '/' '_')"
  git -C Sakka show "${base}:${f}" > "${d}/old_${safe}" || { echo "NG: ${base}:${f} を読めない"; fail=1; continue; }
  perl "${d}/cmp.pl" "${d}/old_${safe}" "Sakka/${f}" "${f}" || fail=1
done < "${d}/oldfiles.txt"

if [ "${fail}" -ne 0 ]; then exit 1; fi
echo "OK: ${base} からの tests の変化は、偽のエージェントが指示を引数でなく指示のファイルから読むようにした行だけ"
exit 0
