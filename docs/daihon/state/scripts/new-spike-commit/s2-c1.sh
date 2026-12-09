#!/usr/bin/env bash
# daihon-check: new-spike-commit/s2-c1
# def-hash: sha256:79569b1006a38bb110ab6c0b0184d7559e95a23d46cd53e27dd8192299e584da
# gekidan new で作ったプロジェクトで、最初の kantoku spike run が結果と試作の箱だけを dev に commit し、
# 作業中のフォルダに .kantoku/・.daihon/ の外の変更が残らず、clone した先にも結果と箱がある。
set -u

# gekidan new は中から呼ばれた印があると断るので、印があれば外さずに終わる
if [ -n "${GEKIDAN_INSIDE_RUN:-}" ]; then
  echo "GEKIDAN_INSIDE_RUN が空でないので、gekidan new を使うこのチェックは確かめられない"
  exit 77
fi
for c in git cargo awk; do
  if ! command -v "${c}" >/dev/null 2>&1; then
    echo "${c} が見つからないので確かめられない"
    exit 77
  fi
done

ROOT="$(pwd)"
for t in kantoku sakka daihon; do
  if [ ! -x "${ROOT}/.tools/bin/${t}" ]; then
    echo ".tools/bin/${t} が無いので確かめられない"
    exit 77
  fi
done

# 準備 N（gekidan-new-project と同じ。gekidan のビルドの置き場は、リポジトリのルートの .tmp/gekidan-target）
export CARGO_TARGET_DIR="${ROOT}/.tmp/gekidan-target"
build_log="$(scripts/build-gekidan.sh 2>&1)"
if [ $? -ne 0 ]; then
  printf '%s\n' "${build_log}" | tail -n 5
  echo "NG: scripts/build-gekidan.sh が失敗した"
  exit 1
fi
G="$(scripts/tools-dir.sh)/gekidan"
D="$(mktemp -d)"
trap 'rm -rf "${D}"' EXIT
export GEKIDAN_HOME="${D}/home" KANTOKU_STATE_DIR="${D}/ks" KANTOKU_DB_PATH="${D}/k.db" PATH="${ROOT}/.tools/bin:${PATH}" \
  GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.invalid GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.invalid

fail=0
ng() { echo "NG: $*"; fail=1; }

"${G}" new "${D}/app" --name app > "${D}/out.txt" 2> "${D}/err.txt"
code=$?
if [ "${code}" -ne 0 ] || [ ! -d "${D}/app" ]; then
  echo "NG: 準備の gekidan new が失敗した（exit=${code}）: $(head -c 300 "${D}/err.txt" | tr '\n' ' ')"
  exit 1
fi
cd "${D}/app" || { echo "NG: \$D/app に入れない"; exit 1; }

# Sakka が書いた形のペルソナと先行調査、一覧の 1 行
mkdir -p daihon/personas daihon/spikes
cat > daihon/personas/plugin-user.md <<'EOF'
---
id: plugin-user
name: プラグインを使う人
---

## 人物像
端末のプラグインを入れて使っている。

## 目的
開いているペインを素早く見渡したい。

## 前提知識
シェルの基本操作は分かる。
EOF
cat > daihon/spikes/pane-api.md <<'EOF'
---
id: pane-api
deadline: 2999-12-31
---

## 問い
ペインの一覧を読めるか？

## 合格条件
- p1: 一覧を読む → ペインの名前が出る
EOF
if ! grep -qx '## シナリオ' daihon/scenarios.md 2>/dev/null; then
  echo "NG: 準備: daihon/scenarios.md に ## シナリオ の見出しが無い"
  exit 1
fi
awk '
  { print }
  $0 == "## シナリオ" {
    print "- `pane-list` [P1] @plugin-user: 開いているペインの一覧を見る"
    print "  - risk: third-party-app"
    print "  - after: spike:pane-api"
  }
' daihon/scenarios.md > "${D}/scenarios.md" && cp "${D}/scenarios.md" daihon/scenarios.md

if ! daihon validate > "${D}/validate.txt" 2>&1; then
  echo "NG: 準備: daihon validate が通らない: $(tail -n 3 "${D}/validate.txt" | tr '\n' ' ')"
  exit 1
fi
if ! { git add -A && git commit -qm spike; }; then
  echo "NG: 準備: git add -A && git commit -qm spike が失敗した"
  exit 1
fi

# 偽の強いモデル
cat > "${D}/fake.sh" <<'EOF'
cat > /dev/null
mkdir -p prototypes/pane-api/out
echo "# pane-api prototype" > prototypes/pane-api/README.md
echo "out/" > prototypes/pane-api/.gitignore
echo "big" > prototypes/pane-api/out/big.bin
echo "KANTOKU_SPIKE_RESULT: go"
echo "KANTOKU_SPIKE_CRITERION: p1 met"
echo "KANTOKU_SPIKE_EVIDENCE: 偽の強いモデルで試した"
EOF

KANTOKU_STRONG_MODEL="cmd:sh ${D}/fake.sh" kantoku spike run pane-api > "${D}/spike.txt" 2>&1
code=$?
echo "exit=${code}"

count="$(git rev-list --count HEAD 2>/dev/null)"
branch="$(git branch --show-current 2>/dev/null)"
files="$(git show --name-only --format= HEAD 2>/dev/null | sed '/^$/d')"
st="$(git status --porcelain 2>/dev/null)"

[ "${code}" = "0" ] || ng "kantoku spike run の終了コードが 0 でない（exit=${code}）"
[ "${count}" = "3" ] || ng "commit の数が 3 でない（${count}）"
[ "${branch}" = "dev" ] || ng "ブランチが dev でない（${branch}）"

want_files="$(printf '%s\n' daihon/state/spikes/pane-api.json prototypes/pane-api/.gitignore prototypes/pane-api/README.md | sort)"
got_files="$(printf '%s\n' "${files}" | sed '/^$/d' | sort)"
if [ "${got_files}" != "${want_files}" ]; then
  ng "HEAD の commit のファイルが pane-api.json・.gitignore・README.md の 3 つだけでない: $(printf '%s' "${files}" | tr '\n' ' ')"
fi

other="$(printf '%s\n' "${st}" | sed '/^$/d' | cut -c4- | sed 's/^"//' | grep -vE '^\.(kantoku|daihon)/')"
if [ -n "${other}" ]; then
  ng "git status --porcelain に .kantoku/・.daihon/ のほかの行がある: $(printf '%s' "${other}" | head -n 5 | tr '\n' ' ')"
fi

# clone した先
if git clone -q "${D}/app" "${D}/clone" 2> "${D}/clone-err.txt" && cd "${D}/clone"; then
  daihon status > "${D}/status.txt" 2>&1
  sc=$?
  if [ "${sc}" -ne 0 ]; then
    ng "clone した先の daihon status が失敗した（${sc}）: $(tail -n 3 "${D}/status.txt" | tr '\n' ' ')"
  elif ! awk '{ id = 0; ok = 0; for (i = 1; i <= NF; i++) { if ($i == "pane-api") id = 1; if ($i == "可") ok = 1 } if (id && ok) f = 1 } END { exit f ? 0 : 1 }' "${D}/status.txt"; then
    ng "clone した先の daihon status で pane-api が「可」でない: $(grep -F 'pane-api' "${D}/status.txt" | tr '\n' ' ')"
  fi
  if [ -d prototypes/pane-api ]; then
    lsout="$(ls -a prototypes/pane-api)"
    printf '%s\n' "${lsout}" | grep -qx 'README.md' || ng "clone した先の prototypes/pane-api に README.md が無い"
    printf '%s\n' "${lsout}" | grep -qx '.gitignore' || ng "clone した先の prototypes/pane-api に .gitignore が無い"
    if printf '%s\n' "${lsout}" | grep -qx 'out'; then
      ng "clone した先の prototypes/pane-api に out がある"
    fi
  else
    ng "clone した先に prototypes/pane-api が無い"
  fi
else
  ng "git clone が失敗した: $(head -c 200 "${D}/clone-err.txt" | tr '\n' ' ')"
fi

cd "${ROOT}" || true
if [ "${fail}" != "0" ]; then
  echo "--- spike.txt ---"
  tail -n 15 "${D}/spike.txt"
  exit 1
fi
exit 0
