#!/usr/bin/env bash
# daihon-check: browser-view/s1-c11
# def-hash: sha256:f45fab9bfa60bebe7eae96c6425a3e8cc84635ff1a229e46bb7a043b7536f138
#
# s1-c1 と同じ下ごしらえ（Daihon/examples/v2 を一時ディレクトリに写して git に 1 回コミットし、
# `daihon view --out view.html`）をしてから view.html を読み、
#   - 状態ごと・部品ごと（「セッション」「知らせと呼び出し」）・優先度ごと（P0〜P3）の並びに切り替える口がある
#   - 最初は状態ごとの並びが出ている
#   - 各行は開閉できる（<details>）
#   - 切り替えと開閉のスクリプトはページの中にだけある（<script src= が無い）
# を確かめる。
# 終了コード: 0 = 通った / 77 = この環境では実行できない / それ以外 = 落ちた
set -u

ROOT="$(pwd)"
export PATH="$ROOT/.tools/bin:$HOME/.cargo/bin:$PATH"

for cmd in git daihon perl; do
  if ! command -v "$cmd" >/dev/null 2>&1; then
    echo "SKIP: $cmd が見つからない" >&2
    exit 77
  fi
done
if [ ! -d "$ROOT/Daihon/examples/v2" ]; then
  echo "SKIP: Daihon/examples/v2 が無い" >&2
  exit 77
fi

WORK="$(mktemp -d "${TMPDIR:-/tmp}/kantoku-s1-c11.XXXXXX")" || exit 77
cleanup() { rm -rf "$WORK"; }
trap cleanup EXIT

cp -R "$ROOT/Daihon/examples/v2" "$WORK/try-view" || { echo "FAIL: 例のコピーに失敗" >&2; exit 1; }
cd "$WORK/try-view" || exit 1

(
  git init -q &&
  git -c user.name=kantoku -c user.email=kantoku@example.invalid add -A &&
  git -c user.name=kantoku -c user.email=kantoku@example.invalid commit -qm base &&
  daihon view --out view.html
) >/dev/null
rc=$?
if [ "$rc" -ne 0 ]; then
  echo "FAIL: 下ごしらえ（daihon view --out view.html）の終了コードが ${rc}" >&2
  exit 1
fi
if [ ! -s view.html ]; then
  echo "FAIL: view.html が空か無い" >&2
  exit 1
fi

fail=0
ng() { echo "FAIL: $*" >&2; fail=1; }

# 1 行にまとめた HTML（タグが行をまたいでも探せるように）
FLAT="$WORK/flat.html"
tr '\n' ' ' < view.html > "$FLAT"

# --- 切り替える口（状態ごと・部品ごと・優先度ごと） ---
# 切り替えの口として、data-view などで見分けられる要素を 3 つ探す。
tab_of() { # $1 = 見出しに含まれるべき文字列。その口の要素（開きタグから閉じタグまで）を出す
  perl -0ne 'while (/(<(\w+)\b[^>]*\bdata-view="[^"]*"[^>]*>.*?<\/\2>)/sg) { print "$1\n" }' "$FLAT" | grep -F -- "$1"
}
STATUS_TAB="$(tab_of '状態ごと' | head -n 1)"
PART_TAB="$(tab_of '部品ごと' | head -n 1)"
PRIO_TAB="$(tab_of '優先度ごと' | head -n 1)"
[ -n "$STATUS_TAB" ] || ng "状態ごとの並びに切り替える口が無い"
if [ -z "$PART_TAB" ]; then
  ng "部品ごとの並びに切り替える口が無い"
fi
if [ -z "$PRIO_TAB" ]; then
  ng "優先度ごとの並びに切り替える口が無い"
fi

# 部品は「セッション」「知らせと呼び出し」
for p in 'セッション' '知らせと呼び出し'; do
  if ! printf '%s' "$PART_TAB" | grep -qF -- "$p" && ! grep -qF -- "data-part=\"$p\"" view.html; then
    ng "部品ごとの並びに「${p}」が無い"
  fi
done
# 優先度は P0〜P3
for p in P0 P1 P2 P3; do
  if ! printf '%s' "$PRIO_TAB" | grep -qF -- "$p" && ! grep -qF -- "data-prio=\"$p\"" view.html; then
    ng "優先度ごとの並びに $p が無い"
  fi
done

# スクリプトがその口を扱っている（部品と優先度で並べ直せる）
SCRIPT="$WORK/script.js"
perl -0ne 'while (/<script\b[^>]*>(.*?)<\/script>/sg) { print "$1\n" }' "$FLAT" > "$SCRIPT"
if [ ! -s "$SCRIPT" ]; then
  ng "ページの中に切り替えのスクリプトが無い"
else
  grep -q 'data-view' "$SCRIPT" || ng "スクリプトが切り替えの口（data-view）を扱っていない"
  grep -q 'data-part' "$SCRIPT" || ng "スクリプトに部品ごとの並べ直しが無い"
  grep -q 'data-prio' "$SCRIPT" || ng "スクリプトに優先度ごとの並べ直しが無い"
fi

# --- 最初は状態ごとの並び ---
# 状態ごとの口が選ばれた印（on / active / aria-selected="true"）を持ち、ほかの口は持たない
selected() { printf '%s' "$1" | grep -Eq 'aria-selected="true"|class="[^"]*\b(on|active|selected|current)\b'; }
if [ -n "$STATUS_TAB" ] && ! selected "$STATUS_TAB"; then
  ng "最初に選ばれている並びが状態ごとになっていない"
fi
if [ -n "$PART_TAB" ] && selected "$PART_TAB"; then ng "最初から部品ごとの口が選ばれている"; fi
if [ -n "$PRIO_TAB" ] && selected "$PRIO_TAB"; then ng "最初から優先度ごとの口が選ばれている"; fi
# 最初に出ている一覧が状態の見出し（手が要る・作業中・まだ・通った）で分かれている
for g in '手が要る' '作業中' 'まだ' '通った'; do
  grep -Eq "class=\"group-title\"[^>]*>(<[^>]*>)*[^<]*${g}" "$FLAT" \
    || perl -0ne 'exit(!(/<h[1-6][^>]*>[^<]*'"$g"'/))' "$FLAT" \
    || ng "最初の並びに状態の見出し「${g}」が無い"
done

# --- 各行は開閉できる（<details>） ---
# 見送り以外のシナリオが、どれも <details> の行（<summary> つき）に入っている
DETAILS="$WORK/details.txt"
perl -0ne 'while (/<details\b[^>]*>\s*<summary\b.*?<\/summary>/sg) { print "$&\n" }' "$FLAT" > "$DETAILS"
for id in session-start session-handoff session-archive done-notify hotkey-resume; do
  grep -qF -- "$id" "$DETAILS" || ng "シナリオ $id の行が開閉できる形（<details> と <summary>）になっていない"
done

# --- スクリプトはページの中にだけ ---
if grep -Eiq '<script[^>]*\bsrc\s*=' view.html; then
  ng "view.html に <script src= がある"
fi

if [ "$fail" -ne 0 ]; then
  exit 1
fi
echo "OK: 状態ごと・部品ごと（セッション・知らせと呼び出し）・優先度ごと（P0〜P3）の切り替えの口があり、最初は状態ごと、各行は <details>、<script src= は無い"
exit 0
