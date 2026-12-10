#!/usr/bin/env bash
# daihon-check: sakka-prompt-in-file/s5-c2
# def-hash: sha256:b4de06d9b7253a9d82fc4d3d210d0c8b9a7c3aeebcdea23fa7d7802c7e01da31
# Sakka の README（英語・日本語）に、指示のファイルの渡し方と上限と未確認の注記があることを確かめる。
set -u
EN="Sakka/README.md"
JA="Sakka/README.ja.md"
if ! command -v perl >/dev/null 2>&1; then
  echo "perl が無いので確かめられない" >&2
  exit 77
fi
fail=0
ng() { echo "NG: $*"; fail=1; }

for f in "${EN}" "${JA}"; do
  if [ ! -f "${f}" ]; then
    echo "NG: ${f} が無い"
    exit 1
  fi
done

for f in "${EN}" "${JA}"; do
  for s in '{prompt_file}' '{kickoff}' '131072' '.daihon/sakka/prompts'; do
    grep -qF -- "${s}" "${f}" || ng "${f} に ${s} が無い"
  done
done

# 同じ行にそろって出るか（perl で、行ごとに全部の語があるかを見る）
has_line() { # file ci word...
  local file="$1" ci="$2"; shift 2
  perl -CSD -Mutf8 -e '
    my ($file, $ci, @w) = @ARGV;
    utf8::decode($_) for @w;
    open(my $fh, "<:encoding(UTF-8)", $file) or exit 2;
    while (my $l = <$fh>) {
      my $ok = 1;
      for my $x (@w) {
        if ($ci) { $ok = 0 unless index(lc($l), lc($x)) >= 0; }
        else     { $ok = 0 unless index($l, $x) >= 0; }
      }
      exit 0 if $ok;
    }
    exit 1;
  ' "${file}" "${ci}" "$@"
}

has_line "${EN}" 1 codex agy 'not verified' || ng "${EN} に codex と agy と not verified がそろって出る行が無い"
has_line "${JA}" 0 codex agy '確かめていない' || ng "${JA} に codex と agy と 確かめていない がそろって出る行が無い"
has_line "${EN}" 0 'last argument' '{kickoff}' || ng "${EN} に last argument と {kickoff} がそろって出る行が無い"
has_line "${JA}" 0 '最後の引数' '{kickoff}' || ng "${JA} に 最後の引数 と {kickoff} がそろって出る行が無い"

if grep -qF -- 'full prompt is added as the last argument' "${EN}"; then
  ng "${EN} に full prompt is added as the last argument の文が残っている"
fi
if grep -qF -- '最後の引数にプロンプトの全文を足します' "${JA}"; then
  ng "${JA} に 最後の引数にプロンプトの全文を足します の文が残っている"
fi

# コードブロックの中の {prompt}
for f in "${EN}" "${JA}"; do
  hit="$(perl -CSD -ne '
    if (/^\s*(```|~~~)/) { $in = !$in; next; }
    if ($in && index($_, "{prompt}") >= 0) { print "$.\n"; }
  ' "${f}" | head -n 5 | tr '\n' ' ')"
  [ -z "${hit}" ] || ng "${f} のコードブロックの中に {prompt} がある（行: ${hit}）"
done

# 英語の README のコードブロックの外のひらがな・カタカナ
hit="$(perl -CSD -ne '
  if (/^\s*(```|~~~)/) { $in = !$in; next; }
  if (!$in && /[\x{3040}-\x{30FF}\x{31F0}-\x{31FF}\x{FF66}-\x{FF9F}]/) { print "$.\n"; }
' "${EN}" | head -n 5 | tr '\n' ' ')"
[ -z "${hit}" ] || ng "${EN} のコードブロックの外にひらがなかカタカナがある（行: ${hit}）"

exit "${fail}"
