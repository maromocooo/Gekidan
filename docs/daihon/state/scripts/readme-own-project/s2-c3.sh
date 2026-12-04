#!/usr/bin/env bash
# daihon-check: readme-own-project/s2-c3
# def-hash: sha256:20c905394fc00032c331fb54864a3ff156565e37c600f800906da9fbbbb8b2ab
# README.md の「自分のプロジェクトで使い始める節」のコマンドを、空の git のフォルダで
# にせのエージェントとにせの開発役を使って kantoku fix の行まで上から順に打ち（PATH の行は除く）、
# kantoku fix の確認・開発役の呼び出し・判定の行を確かめる。
# 定義の `.tmp/own-project-fix/` に当たる作業用フォルダは、毎回 mktemp で新しく作って最後に消す。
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
own="${d}/own-project-fix"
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
実行すると、あいさつを 1 行出す小さな CLI。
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

- `hello-own` [P0] @solo-dev: 実行して、あいさつを 1 行出す

## 見送り
S
cat > daihon/scenarios/hello-own.md <<'S'
---
id: hello-own
---

## 概要
実行すると、あいさつが出る。

## 要件
- r1: 実行すると、あいさつが 1 行出る

## ステップ

### Step 1: あいさつを出す
- [auto] s1-c1: `bin/hello` を実行する → `hello` と出る
  - covers: r1
S
exit 0
EOF
chmod +x "${agent}"

# --- にせの開発役（記録ファイルに 1 行足し、app/bin/hello を作って終了コード 0） ---
worker="${own}/fake-worker.sh"
cat > "${worker}" <<EOF
#!/usr/bin/env bash
echo "worker called" >> "${own}/worker.log"
mkdir -p "${app}/bin"
printf '#!/bin/sh\necho hello\n' > "${app}/bin/hello"
chmod +x "${app}/bin/hello"
exit 0
EOF
chmod +x "${worker}"
: > "${own}/worker.log"

# --- にせの強いモデル（作業フォルダで bin/hello を実行し、hello と出れば passed、でなければ failed と答える） ---
strong="${own}/fake-strong.sh"
cat > "${strong}" <<'EOF'
#!/usr/bin/env bash
cat > /dev/null
if [ -x bin/hello ] && bin/hello 2>/dev/null | grep -q 'hello'; then
  echo "KANTOKU_VERIFY_RESULT: passed"
  echo "KANTOKU_VERIFY_SUMMARY: bin/hello が hello と出した"
else
  echo "KANTOKU_VERIFY_RESULT: failed"
  echo "KANTOKU_VERIFY_SUMMARY: bin/hello が無いか hello と出ない"
fi
exit 0
EOF
chmod +x "${strong}"

# --- PATH と環境 ---
export PATH="${fakebin}:${tools}:${PATH}"
export SAKKA_AGENT_CMD="${agent}"
export KANTOKU_STRONG_MODEL="cmd:${strong}"
export KANTOKU_WORKER="cmd:${worker}"
unset SAKKA_AGENT SAKKA_AGENT_ONESHOT_CMD 2>/dev/null || true

# --- PATH の行を除いたコマンドを app の中で kantoku fix の行まで上から順に打つ ---
ran_fix=0
n=0
while IFS= read -r cmd; do
  n=$((n + 1))
  case "${cmd}" in
    *PATH*) echo "（PATH の行は飛ばす: ${cmd}）"; continue ;;
  esac
  case "${cmd}" in
    "kantoku fix"*)
      run="$(printf '%s' "${cmd}" | sed 's/<id>/hello-own/g')"
      echo "--- \$ echo y | ${run}"
      ( cd "${app}" && printf 'y\n' | bash -c "${run}" ) > "${d}/fix-out.txt" 2> "${d}/fix-err.txt"
      code=$?
      echo "[標準出力]"; cat "${d}/fix-out.txt"
      echo "[標準エラー]"; cat "${d}/fix-err.txt"
      echo "（終了コード ${code}）"
      ran_fix=1
      break
      ;;
  esac
  echo "--- \$ ${cmd}"
  ( cd "${app}" && bash -c "${cmd}" ) < /dev/null > "${d}/out-${n}.txt" 2>&1
  code=$?
  cat "${d}/out-${n}.txt"
  echo "（終了コード ${code}）"
done < "${d}/cmds.txt"

if [ "${ran_fix}" -ne 1 ]; then
  ng "節に kantoku fix の行がありません"
else
  if ! grep -qF '[y/N]' "${d}/fix-out.txt" "${d}/fix-err.txt"; then
    ng "kantoku fix の出力に [y/N] が出ていません"
  fi
  last="$(grep -v '^[[:space:]]*$' "${d}/fix-out.txt" | tail -n 1)"
  case "${last}" in
    "判定: "*) : ;;
    *) ng "kantoku fix の標準出力の最後の空でない行が「判定: 」で始まりません: ${last}" ;;
  esac
fi

if [ ! -s "${own}/worker.log" ]; then
  ng "にせの開発役の記録ファイルが空です（開発役が呼ばれていない）"
fi
if [ ! -f "${app}/bin/hello" ]; then
  ng "app/bin/hello ができていません"
fi

for a in claude codex agy; do
  if [ -s "${own}/${a}.log" ]; then
    ng "にせの ${a} が呼ばれました: $(head -n 3 "${own}/${a}.log")"
  fi
done

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
echo "OK: kantoku fix が確認を聞き、にせの開発役が呼ばれて bin/hello ができ、標準出力の最後が判定の行"
exit 0
