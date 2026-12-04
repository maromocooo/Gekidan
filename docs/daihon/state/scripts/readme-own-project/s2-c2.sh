#!/usr/bin/env bash
# daihon-check: readme-own-project/s2-c2
# def-hash: sha256:48831de84d8ed382737da22f447b09b412882aef4604f1fd6bd4b4bc42d76c92
# README.md の「自分のプロジェクトで使い始める節」のコマンドを、空の git のフォルダで
# にせのエージェントを使って上から順に打ち（PATH の行と kantoku fix の行は除く）、スキル・台本・commit・見張り・ページを確かめる。
# 定義の `.tmp/own-project/` に当たる作業用フォルダは、毎回 mktemp で新しく作って最後に消す。
set -u

root="$(pwd)"
tools="${root}/.tools/bin"
for t in daihon kantoku sakka; do
  if [ ! -x "${tools}/${t}" ]; then
    echo "SKIP: ${tools}/${t} がありません（道具がビルドされていない）"
    exit 77
  fi
done
if [ ! -f README.md ]; then
  echo "NG: README.md がありません"
  exit 1
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT
own="${d}/own-project"
mkdir -p "${own}"

fail=0
ng() { echo "NG: $*"; fail=1; }

# --- README.md の Quick start の次の ## 節のコードブロックからコマンドを取り出す ---
awk '
  BEGIN { inq = 0; ins = 0; fence = 0; blk = 0 }
  {
    line = $0
    isfence = (line ~ /^[ \t]*(```|~~~)/)
    if (!fence && line ~ /^## /) {
      if (ins) { exit }
      if (inq) { ins = 1; next }
      if (line ~ /^## Quick start/) { inq = 1 }
      next
    }
    if (isfence) {
      if (ins && !fence) { blk++ }
      fence = !fence
      next
    }
    if (ins && fence && blk == 1) { print line }
  }
' README.md | sed -e 's/[[:space:]]#.*$//' -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//' \
  | grep -v '^$' | grep -v '^#' > "${d}/cmds.txt" || true

if [ ! -s "${d}/cmds.txt" ]; then
  echo "NG: ## Quick start の次の節にコマンドのコードブロックがありません"
  exit 1
fi
echo "--- 節のコマンド ---"
cat "${d}/cmds.txt"

# --- 空の git のフォルダ app（名義は app の中だけ） ---
app="${own}/app"
mkdir -p "${app}"
git -C "${app}" init -q
git -C "${app}" config user.name "own-project-test"
git -C "${app}" config user.email "own-project-test@example.invalid"

# --- にせの claude・codex・agy（呼ばれたら記録ファイルに 1 行足して終了コード 1） ---
fakebin="${own}/fakebin"
mkdir -p "${fakebin}"
for a in claude codex agy; do
  : > "${own}/${a}.log"
  cat > "${fakebin}/${a}" <<EOF
#!/usr/bin/env bash
echo "${a} \$*" >> "${own}/${a}.log"
exit 1
EOF
  chmod +x "${fakebin}/${a}"
done

# --- にせのエージェント（台本ディレクトリに仕様・ペルソナ 1 人・シナリオ 1 本を書く） ---
agent="${own}/fake-agent.sh"
cat > "${agent}" <<'EOF'
#!/usr/bin/env bash
set -eu
r="${SAKKA_ROOT:-.}"
cd "${r}"
if [ ! -f .daihon.toml ]; then
  printf 'script_dir = "daihon"\nscenarios_dir = "scenarios"\nstate_dir = ".daihon"\n' > .daihon.toml
fi
mkdir -p daihon/personas daihon/scenarios
cat > daihon/spec.md <<'S'
---
daihon: 2
project: hello-app
title: あいさつのアプリ
---

# あいさつのアプリ

## 目的
名前を渡すと、あいさつを 1 行出す小さな CLI。
S
cat > daihon/personas/solo-dev.md <<'S'
---
id: solo-dev
name: ひとりで開発する人
---

## 人物像
ひとりで小さなプロダクトを作っている。

## 目的
ターミナルからすぐにあいさつを出したい。

## 前提知識
- シェルの基本操作と終了コードは分かる
S
cat > daihon/scenarios.md <<'S'
# シナリオ一覧

## シナリオ

- `hello-own` [P0] @solo-dev: 名前を渡して、あいさつを 1 行出す

## 見送り
S
cat > daihon/scenarios/hello-own.md <<'S'
---
id: hello-own
---

## 概要
名前を渡すと、あいさつが出る。

## 要件
- r1: 名前を 1 つ渡すと、あいさつが 1 行出る

## ステップ

### Step 1: あいさつを出す
- [auto] s1-c1: `./hello taro` を実行する → 終了コード 0 で `hello, taro` と出る
  - covers: r1
S
exit 0
EOF
chmod +x "${agent}"

# --- PATH と環境 ---
export PATH="${fakebin}:${tools}:${PATH}"
export SAKKA_AGENT_CMD="${agent}"
export KANTOKU_STRONG_MODEL=none
unset SAKKA_AGENT SAKKA_AGENT_ONESHOT_CMD 2>/dev/null || true

# --- PATH の行と kantoku fix の行を除いたコマンドを app の中で上から順に打つ ---
ran_write=0
ran_watch=0
ran_view=0
n=0
while IFS= read -r cmd; do
  n=$((n + 1))
  case "${cmd}" in
    *PATH*) echo "（PATH の行は飛ばす: ${cmd}）"; continue ;;
    "kantoku fix"*) echo "（kantoku fix の行は飛ばす（s2-c3 で確かめる）: ${cmd}）"; continue ;;
  esac
  case "${cmd}" in
    "daihon view"*)
      run="daihon view --out \"${own}/page.html\""
      ;;
    *)
      run="${cmd}"
      ;;
  esac
  echo "--- \$ ${run}"
  ( cd "${app}" && bash -c "${run}" ) < /dev/null > "${d}/out-${n}.txt" 2>&1
  code=$?
  cat "${d}/out-${n}.txt"
  echo "（終了コード ${code}）"

  case "${cmd}" in
    "sakka write"*)
      ran_write=1
      if ! ( cd "${app}" && daihon validate ) > "${d}/validate.txt" 2>&1; then :; fi
      cat "${d}/validate.txt"
      if ! grep -q 'エラー 0 件' "${d}/validate.txt"; then
        ng "sakka write のあと daihon validate のエラーが 0 件ではありません"
      fi
      if ! git -C "${app}" rev-parse -q --verify HEAD > /dev/null 2>&1; then
        ng "sakka write のあと app に commit がありません"
      else
        script_dir="$(sed -n 's/^[[:space:]]*script_dir[[:space:]]*=[[:space:]]*"\(.*\)".*/\1/p' "${app}/.daihon.toml" 2>/dev/null | head -n 1)"
        [ -n "${script_dir}" ] || script_dir="daihon"
        script_dir="${script_dir%/}"
        git -C "${app}" show --name-only --pretty=format: HEAD | grep -v '^$' > "${d}/changed.txt"
        echo "最新の commit が変えたファイル:"
        cat "${d}/changed.txt"
        if [ ! -s "${d}/changed.txt" ]; then
          ng "最新の commit が変えたファイルがありません"
        fi
        while IFS= read -r f; do
          case "${f}" in
            "${script_dir}"/*|.daihon.toml) : ;;
            *) ng "最新の commit に台本ディレクトリと .daihon.toml の外のファイルがあります: ${f}" ;;
          esac
          case "${f}" in
            .claude/*) ng "最新の commit に .claude/ が含まれています: ${f}" ;;
          esac
        done < "${d}/changed.txt"
      fi
      ;;
    "kantoku watch"*)
      ran_watch=1
      if [ "${code}" -ne 0 ]; then
        ng "見張りが終了コード ${code} で終わりました（最後まで走っていない）"
      fi
      if ! grep -q 'hello-own/' "${d}/out-${n}.txt"; then
        ng "見張りの出力に hello-own/ が出ていません"
      fi
      ;;
    "daihon view"*)
      ran_view=1
      ;;
  esac
done < "${d}/cmds.txt"

[ "${ran_write}" -eq 1 ] || ng "節に sakka write の行がありません"
[ "${ran_watch}" -eq 1 ] || ng "節に kantoku watch の行がありません"
[ "${ran_view}" -eq 1 ] || ng "節に daihon view の行がありません"

if [ ! -f "${app}/.claude/skills/sakka/SKILL.md" ]; then
  ng "app/.claude/skills/sakka/SKILL.md ができていません"
fi

if [ ! -f "${own}/page.html" ]; then
  ng "page.html ができていません"
elif ! grep -q 'hello-own' "${own}/page.html"; then
  ng "page.html に hello-own がありません"
fi

for a in claude codex agy; do
  if [ -s "${own}/${a}.log" ]; then
    ng "にせの ${a} が呼ばれました: $(head -n 3 "${own}/${a}.log")"
  fi
done

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
echo "OK: 節のコマンドで、スキル・台本・commit・見張り・ページが期待どおり"
exit 0
