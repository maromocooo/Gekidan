#!/usr/bin/env bash
# daihon-check: browser-view/s1-c16
# def-hash: sha256:6afaeb7f7449ddda9787abfc5b703f8aa06cc6048badd2bb1a4b969c5a7d458d
# 見本の done-notify の人の確認 s2-c2 に steps・ok の補助行を足してから
# daihon validate と daihon view --out view.html を走らせ、
# 「あなたがやること」の s2-c2 のカードに 見出し・すること 2 手・こうなれば OK が出て、
# コマンド sample-cli watch demo -- false と ID の s2-c2 が閉じた「くわしく」の中にだけあるかを確かめる
set -u

if ! command -v daihon >/dev/null 2>&1; then
  if [ -x "${HOME}/Gekidan/.tools/bin/daihon" ]; then
    PATH="${HOME}/Gekidan/.tools/bin:${PATH}"
  else
    echo "daihon が見つからないので実行できない" >&2
    exit 77
  fi
fi
command -v perl >/dev/null 2>&1 || { echo "perl が無いので実行できない" >&2; exit 77; }
command -v git >/dev/null 2>&1 || { echo "git が無いので実行できない" >&2; exit 77; }

ROOT="$(pwd)"
[ -d "${ROOT}/Daihon/examples/v2" ] || { echo "NG: Daihon/examples/v2 が無い"; exit 1; }
mkdir -p "${ROOT}/.tmp"
D="$(mktemp -d "${ROOT}/.tmp/try-view-title.XXXXXX")" || { echo "NG: 一時フォルダが作れない"; exit 1; }
trap 'rm -rf "${D}"' EXIT

GITC=(git -c user.name=kantoku-verify -c user.email=verify@example.invalid -c commit.gpgsign=false)

cp -R "${ROOT}/Daihon/examples/v2/." "${D}" || { echo "NG: 見本を写せない"; exit 1; }
cd "${D}" || { echo "NG: 一時フォルダに入れない"; exit 1; }
"${GITC[@]}" init -q && "${GITC[@]}" add -A && "${GITC[@]}" commit -qm base \
  || { echo "NG: git init / commit に失敗した"; exit 1; }

SC="daihon/scenarios/done-notify.md"

# 足す前の形式チェック（警告の数を比べるため）
pre_out="$(daihon validate 2>&1)"
pre_code=$?

# 1) grep で s2-c2 に title の補助行があるか
g_out="$(grep -A3 's2-c2:' "${SC}")" || { echo "NG: grep -A3 's2-c2:' が何も見つけない"; exit 1; }
echo "${g_out}"
title="$(printf '%s\n' "${g_out}" | sed -n 's/^  - title: //p' | head -n 1)"
if [ -z "${title}" ]; then
  echo "NG: 見本の s2-c2 に title の補助行（見出し）が書いていない"
  exit 1
fi

perl -0pi -e 's/(s2-c2: [^\n]*\n)/${1}  - steps: 失敗するコマンドを見張る, 通知センターを開く\n  - ok: 題名と本文に、失敗と終了コードが読める大きさで出ている\n/' "${SC}" \
  || { echo "NG: 補助行を足せない"; exit 1; }

# 2) daihon validate: エラー 0 件・警告 2 件（足す前と同じ）
v_out="$(daihon validate 2>&1)"
v_code=$?
echo "${v_out}"
if [ "${v_code}" -ne 0 ]; then
  echo "NG: 補助行を足したあとの daihon validate が終了コード ${v_code} で終わった"
  exit 1
fi
if ! printf '%s\n' "${v_out}" | grep -q 'エラー 0 件、警告 2 件'; then
  echo "NG: 補助行を足したあとの daihon validate がエラー 0 件・警告 2 件にならない（$(printf '%s\n' "${v_out}" | tail -n 1)）"
  exit 1
fi
if [ "${pre_code}" -ne 0 ] || ! printf '%s\n' "${pre_out}" | grep -q 'エラー 0 件、警告 2 件'; then
  echo "NG: 足す前の daihon validate がエラー 0 件・警告 2 件でなく、足す前と同じと言えない（$(printf '%s\n' "${pre_out}" | tail -n 1)）"
  exit 1
fi

# 3) daihon view --out view.html
if ! daihon view --out view.html; then
  echo "NG: daihon view --out view.html が失敗した"
  exit 1
fi
[ -s view.html ] || { echo "NG: view.html が書き出されていない"; exit 1; }

# 「あなたがやること」の欄（<section class="todo">）の中から s2-c2 のカードを取り出す
# カードは done-notify の s2-c2 を指す task の div から、次の task または欄の終わりまで
TITLE="${title}" perl -0ne '
  my ($todo) = /<section class="todo">(.*?)<\/section>/s or do { print "NOTODO\n"; exit };
  $todo =~ /あなたがやること/ or do { print "NOTODO\n"; exit };
  my @cards = split /(?=<div class="task")/, $todo;
  my @hit = grep { /^<div class="task"[^>]*id="todo-done-notify-s2-c2"/ } @cards;
  @hit == 1 or do { print "NOCARD\n"; exit };
  my $c = $hit[0];
  my ($det_open, $inner) = $c =~ /(<details class="more"[^>]*>)(.*?)<\/details>/s
    or do { print "NODETAILS\n"; exit };
  (my $outer = $c) =~ s/<details class="more"[^>]*>.*?<\/details>//s;
  print "DETAILS_OPEN\n" if $det_open =~ /\bopen\b/;
  (my $ot = $outer) =~ s/<[^>]*>//g;
  (my $it = $inner) =~ s/<[^>]*>//g;
  my $t = $ENV{TITLE};
  print "TITLE_OK\n" if index($ot, $t) >= 0;
  my ($steps) = $outer =~ /すること：.*?<ol[^>]*>(.*?)<\/ol>/s;
  my @li = defined $steps ? ($steps =~ /<li>(.*?)<\/li>/sg) : ();
  print "STEPS_N=" . scalar(@li) . "\n";
  print "STEP1_OK\n" if @li && $li[0] =~ /失敗するコマンドを見張る/;
  print "STEP2_OK\n" if @li > 1 && $li[1] =~ /通知センターを開く/;
  print "OK_OK\n" if $ot =~ /こうなれば OK：\s*題名と本文に、失敗と終了コードが読める大きさで出ている/;
  print "CMD_OUT\n" if index($ot, "sample-cli watch demo -- false") >= 0;
  print "ID_OUT\n" if index($ot, "s2-c2") >= 0;
  print "CMD_IN\n" if index($it, "sample-cli watch demo -- false") >= 0;
  print "ID_IN\n" if index($it, "s2-c2") >= 0;
' view.html > card.txt
r="$(cat card.txt)"

has() { printf '%s\n' "${r}" | grep -qx "$1"; }

if has NOTODO; then echo "NG: view.html に「あなたがやること」の欄が無い"; exit 1; fi
if has NOCARD; then echo "NG: 「あなたがやること」に done-notify の s2-c2 のカードが 1 枚だけ見つからない"; exit 1; fi
if has NODETAILS; then echo "NG: s2-c2 のカードに「くわしく」（<details>）が無い"; exit 1; fi
if has DETAILS_OPEN; then echo "NG: s2-c2 のカードの「くわしく」が最初から開いている"; exit 1; fi
has TITLE_OK || { echo "NG: s2-c2 のカードに見本の見出し「${title}」が出ていない"; exit 1; }
if ! has "STEPS_N=2"; then
  echo "NG: s2-c2 のカードの すること が 2 手になっていない（$(printf '%s\n' "${r}" | grep '^STEPS_N=')）"
  exit 1
fi
has STEP1_OK || { echo "NG: s2-c2 のカードの すること の 1 手目が「失敗するコマンドを見張る」でない"; exit 1; }
has STEP2_OK || { echo "NG: s2-c2 のカードの すること の 2 手目が「通知センターを開く」でない"; exit 1; }
has OK_OK || { echo "NG: s2-c2 のカードに こうなれば OK の 1 行が出ていない"; exit 1; }
if has CMD_OUT; then echo "NG: コマンド sample-cli watch demo -- false が s2-c2 のカードの「くわしく」の外に出ている"; exit 1; fi
if has ID_OUT; then echo "NG: ID の s2-c2 が s2-c2 のカードの「くわしく」の外に出ている"; exit 1; fi
has CMD_IN || { echo "NG: コマンド sample-cli watch demo -- false が s2-c2 のカードの「くわしく」の中に無い"; exit 1; }
has ID_IN || { echo "NG: ID の s2-c2 が s2-c2 のカードの「くわしく」の中に無い"; exit 1; }

echo "s2-c2 のカード: 見出し「${title}」・すること 2 手・こうなれば OK が出て、コマンドと ID は閉じた「くわしく」の中にだけある"
exit 0
