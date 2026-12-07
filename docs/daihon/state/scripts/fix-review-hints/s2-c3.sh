#!/usr/bin/env bash
# daihon-check: fix-review-hints/s2-c3
# def-hash: sha256:ccca3b30920dc7760770754e8df237deea5dddc2d749d98ba599f24b73a5aced
# s2-c1 と同じ準備（見本の台本 v2 の写しに、前からある README.md・docs/usage.md・
# tests/test_cli.sh・src/app.sh を足し、commit の前に準備 H で session-handoff/s1-c1 の
# チェックの行・状態の記録・再実行用スクリプトを除いてから git に入れる）と、s2-c1 と同じ
# にせの開発役で、session-handoff の修正ループを --json 付きでモデルなしで回し、
# changed_existing の中身を確かめる。

ROOT="$(pwd)"

KANTOKU=""
if command -v kantoku >/dev/null 2>&1; then
  KANTOKU="$(command -v kantoku)"
elif [ -x "${HOME}/Gekidan/.tools/bin/kantoku" ]; then
  KANTOKU="${HOME}/Gekidan/.tools/bin/kantoku"
elif [ -x "${ROOT}/Kantoku/target/release/kantoku" ]; then
  KANTOKU="${ROOT}/Kantoku/target/release/kantoku"
else
  echo "kantoku の実行ファイルが見つからない"
  exit 77
fi
if [ ! -d "${ROOT}/Daihon/examples/v2" ] || [ ! -d "${ROOT}/Daihon/examples/sample-project" ]; then
  echo "見本（Daihon/examples/v2 か sample-project）が見つからない"
  exit 77
fi
command -v git >/dev/null 2>&1 || { echo "git が無い"; exit 77; }
command -v jq >/dev/null 2>&1 || { echo "jq が無い"; exit 77; }

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

w="${d}/try-fixhints6"
tools="${d}/try-fixhints-tools"
json="${d}/try-fixhints6.json"
H="${d}/h"
mkdir -p "${tools}" "${H}" || exit 1
cp -R "${ROOT}/Daihon/examples/v2" "${w}" || { echo "NG: 見本の写しに失敗"; exit 1; }

# 写しに前からあるファイルを作り、準備 H をしてから git に入れる（s2-c1 と同じ）
(
  cd "${w}" &&
    mkdir -p docs tests src &&
    printf '%s\n' '# demo' '引き継ぎ先は 1 つだけ指定できる' >README.md &&
    printf '%s\n' 'usage: demo' >docs/usage.md &&
    printf '%s\n' 'test "$(sh src/app.sh)" = one' >tests/test_cli.sh &&
    printf '%s\n' 'echo one' >src/app.sh &&
    awk '/^- \[auto\] s1-c1:/{skip=1;next} skip&&/^  - /{next} {skip=0;print}' daihon/scenarios/session-handoff.md >"${H}/sh.md" &&
    cp "${H}/sh.md" daihon/scenarios/session-handoff.md &&
    jq 'del(.checks["s1-c1"])' daihon/state/scenarios/session-handoff.json >"${H}/sh.json" &&
    cp "${H}/sh.json" daihon/state/scenarios/session-handoff.json &&
    rm -f daihon/state/scripts/session-handoff/s1-c1.sh &&
    git init -q &&
    git add -A &&
    git -c user.name=t -c user.email=t@example.invalid commit -qm base
) || { echo "NG: 写しの準備（前からあるファイル・準備 H・commit）に失敗"; exit 1; }

# にせの開発役（s2-c1 と同じ）
cat >"${tools}/worker.sh" <<'EOF'
printf '%s\n' '# demo' '引き継ぎ先はいくつでも指定できる' > README.md
printf '%s\n' 'option: --to' 'option: --all' >> docs/usage.md
printf '%s\n' 'test "$(sh src/app.sh)" = two' > tests/test_cli.sh
printf '%s\n' 'echo two' > src/app.sh
mkdir -p tests
printf '%s\n' 'test 1 = 1' > tests/test_new.sh
touch fixed.txt
EOF

code=0
(
  cd "${w}" &&
    SAMPLE_CLI_FULL=1 PATH="${ROOT}/Daihon/examples/sample-project:${PATH}" \
      "${KANTOKU}" fix --scenario session-handoff --yes --no-model --max-retries 1 \
      --worker "cmd:sh ${tools}/worker.sh" --json >"${json}" 2>"${d}/err.txt"
) || code=$?

fail=0
if [ "${code}" -ne 0 ]; then
  echo "NG: kantoku fix の終了コードが ${code}"
  fail=1
else
  echo "OK: kantoku fix の終了コードが 0"
fi

expected='[{"path":"README.md","kind":"doc","added":1,"removed":1},{"path":"docs/usage.md","kind":"doc","added":2,"removed":0},{"path":"tests/test_cli.sh","kind":"test","added":1,"removed":1}]'
got="$(jq -c '[.changed_existing[] | {path, kind, added, removed}] | sort_by(.path)' "${json}" 2>"${d}/jq-err.txt")"
jcode=$?
if [ "${jcode}" -ne 0 ]; then
  echo "NG: jq が終了コード ${jcode} で落ちた"
  cat "${d}/jq-err.txt" >&2
  fail=1
elif [ "${got}" = "${expected}" ]; then
  echo "OK: jq の出力が期待どおり: ${got}"
else
  echo "NG: jq の出力が期待と違う（実際: ${got}）"
  echo "期待: ${expected}" >&2
  fail=1
fi

if [ "${fail}" -ne 0 ]; then
  echo "--- 標準出力（JSON） ---" >&2
  cat "${json}" >&2
  echo "--- 標準エラー ---" >&2
  tail -n 40 "${d}/err.txt" >&2
fi
exit "${fail}"
