#!/usr/bin/env bash
# daihon-check: kantoku-prompt-not-arg/s2-c1
# def-hash: sha256:172d36f2366b03fbd8650d41f9559e2c587e8ba1458816b5b9550f577e1ac7d5
# 大きさを見るテスト（名前に arg_size）が通り、本番で起こす直前の形に頼みの全文を
# 引数として戻した写し（claude の開発役 / アプリのモデルの codex）では落ちることを見る。
set -u

export PATH="${HOME}/.cargo/bin:${PATH}"
if ! command -v cargo >/dev/null 2>&1; then
  echo "cargo が見つからないため実行できない" >&2
  exit 77
fi
for t in perl tar awk; do
  if ! command -v "${t}" >/dev/null 2>&1; then
    echo "${t} が見つからないため実行できない" >&2
    exit 77
  fi
done
if [ ! -d Kantoku/crates/kantoku-core ]; then
  echo "NG: Kantoku/crates/kantoku-core が無い"
  exit 1
fi

ROOT="$(pwd)"
W="$(mktemp -d)"
trap 'rm -rf "${W}"' EXIT

# ---- 1. そのままの Kantoku で arg_size のテスト ----
( cd Kantoku && cargo test --locked -p kantoku-core arg_size ) > "${W}/out0.txt" 2>&1
code0=$?
if [ "${code0}" -ne 0 ]; then
  echo "NG: Kantoku での cargo test --locked -p kantoku-core arg_size の終了コードが ${code0}（0 でない）"
  grep -E 'FAILED|error(\[|:)' "${W}/out0.txt" | head -5
  exit 1
fi
if ! grep -E 'test result: ok\. [0-9]+ passed' "${W}/out0.txt" | grep -Eq 'ok\. [1-9][0-9]* passed'; then
  echo "NG: arg_size の cargo test の test result: ok の行に 1 以上の passed が無い（名前に arg_size を含むテストが走っていない）"
  exit 1
fi

# ---- 2. arg_size のテストの関数の直前の属性の行に cfg( が無い ----
files="$(grep -rlE 'fn[[:space:]]+[A-Za-z0-9_]*arg_size' Kantoku/crates --include='*.rs' 2>/dev/null)"
if [ -z "${files}" ]; then
  echo "NG: 名前に arg_size を含むテストの関数が Kantoku/crates に見つからない"
  exit 1
fi
printf '%s\n' "${files}" | while IFS= read -r f; do
  awk -v F="${f}" '
    /^[[:space:]]*#\[/ { buf = buf "\n" $0; next }
    /^[[:space:]]*\/\// { next }
    /^[[:space:]]*(pub[^ ]* +)?(async +)?fn[[:space:]]+[A-Za-z0-9_]*arg_size/ {
      if (buf ~ /test/) {
        print "TESTFN " F
        if (buf ~ /cfg\(/) { print "CFG " F ": " $0 }
      }
    }
    { buf = "" }
  ' "${f}"
done > "${W}/attrs.txt"
if ! grep -q '^TESTFN ' "${W}/attrs.txt"; then
  echo "NG: 名前に arg_size を含む #[test] の関数が見つからない"
  exit 1
fi
if grep -q '^CFG ' "${W}/attrs.txt"; then
  echo "NG: 名前に arg_size を含むテストの関数の直前の属性に cfg( がある: $(grep '^CFG ' "${W}/attrs.txt" | head -1 | cut -c5-)"
  exit 1
fi

# ---- 3. 写しを 2 つ作り、本番で起こす直前の形に頼みの全文を足す ----
for k in k1 k2; do
  mkdir -p "${W}/${k}"
  ( cd Kantoku && tar --exclude='./target' --exclude='./node_modules' --exclude='*/node_modules' -cf - . ) | ( cd "${W}/${k}" && tar -xf - )
done

cat > "${W}/mut.pl" <<'PERL'
use strict; use warnings;
my ($mode, $file) = @ARGV;
open(my $fh, '<', $file) or die "open $file: $!";
local $/; my $src = <$fh>; close $fh;
# テストの mod より前（本番のコード）だけを見る
my $cut = length($src);
if ($src =~ /^#\[cfg\(test\)\]/m) { $cut = $-[0]; }
my $prod = substr($src, 0, $cut);
my @regions;
if ($mode eq 'k1') {
  while ($prod =~ /impl(?:<[^>]*>)?\s+(?:[\w:]+\s+for\s+)?ClaudeWorkerRunner\s*(?<blk>\{(?:[^{}]++|(?&blk))*+\})/g) {
    push @regions, [$-[0], $+[0]];
  }
} else {
  push @regions, [0, length($prod)];
}
my @cands;
for my $r (@regions) {
  my ($s, $e) = @$r;
  my $part = substr($prod, $s, $e - $s);
  while ($part =~ /fn\s+(?<name>\w+)\s*(?<pp>\((?:[^()]++|(?&pp))*+\))\s*->\s*(?<ret>(?:[\w]+::)*CommandSpec)\s*(?<body>\{(?:[^{}]++|(?&body))*+\})/g) {
    my ($name, $ret, $body) = ($+{name}, $+{ret}, $+{body});
    my $bs = $s + $-[0] + (length($&) - length($body));
    next if $name eq 'command' || $name eq 'command_with_repo';
    my $calls = ($mode eq 'k1') ? ($body =~ /\bcommand\s*\(/) : ($body =~ /\bcommand(?:_with_repo)?\s*\(/);
    next unless $calls;
    push @cands, [$name, $ret, $bs, length($body), $body];
  }
}
if (@cands != 1) {
  print STDERR "candidates=" . scalar(@cands) . " " . join(",", map { $_->[0] } @cands) . "\n";
  exit 3;
}
my ($name, $ret, $bs, $bl, $body) = @{$cands[0]};
my $cond = ($mode eq 'k1') ? 'true' : '__kpa.args.iter().any(|a| a == "-")';
my $new = "{ let mut __kpa: $ret = (|| $body)(); if $cond { let __p = __kpa.stdin.clone().unwrap_or_default(); __kpa.args.push(__p); } __kpa }";
substr($src, $bs, $bl) = $new;
open(my $oh, '>', $file) or die "write $file: $!";
print $oh $src; close $oh;
print "$name\n";
PERL

if ! perl "${W}/mut.pl" k1 "${W}/k1/crates/kantoku-core/src/workers/runner.rs" > "${W}/mut-k1.txt" 2>&1; then
  echo "NG: workers/runner.rs に、claude の開発役を本番で起こす直前の形を返す関数（r7 の口を通したあとのもの）が 1 つに決まらず、頼みの全文を足す変更ができない（$(tr '\n' ' ' < "${W}/mut-k1.txt")）"
  exit 1
fi
if ! perl "${W}/mut.pl" k2 "${W}/k2/crates/kantoku-core/src/llm/cli.rs" > "${W}/mut-k2.txt" 2>&1; then
  echo "NG: llm/cli.rs に、アプリのモデルを本番で起こす直前の形を返す関数が 1 つに決まらず、codex の頼みの全文を足す変更ができない（$(tr '\n' ' ' < "${W}/mut-k2.txt")）"
  exit 1
fi

# ---- 4. 写しの中で arg_size のテストが落ちる ----
fail=0
for k in k1 k2; do
  ( cd "${W}/${k}" && CARGO_TARGET_DIR="${W}/target" cargo test --locked -p kantoku-core arg_size ) > "${W}/out-${k}.txt" 2>&1
  c=$?
  if [ "${c}" -eq 0 ]; then
    echo "NG: \$W/${k} の cargo test arg_size が終了コード 0（全文を引数に戻しても落ちない）"
    fail=1
    continue
  fi
  if ! grep -Eq 'arg_size[A-Za-z0-9_:]* \.\.\. FAILED' "${W}/out-${k}.txt"; then
    echo "NG: \$W/${k} の cargo test の出力に、名前に arg_size を含むテストの FAILED の行が無い（終了コード ${c}）"
    grep -E '^error' "${W}/out-${k}.txt" | head -3
    fail=1
  fi
done
exit "${fail}"
