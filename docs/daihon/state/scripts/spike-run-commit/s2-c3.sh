#!/usr/bin/env bash
# daihon-check: spike-run-commit/s2-c3
# def-hash: sha256:f2cc90456846766f1dd8f56caf1f6e8629f43375bf95c37c2e3d72ed5bf074ec
# デーモンの印の pid が動いているあいだは commit せず結果だけ記録してコマンドを出す。
# 印の pid が終わったプロセスなら（古い印）回していないとみなして commit する。
set -u

ROOT="$(pwd)"
for t in "${ROOT}/.tools/bin/kantoku" "${ROOT}/Daihon/examples/v2/.daihon.toml"; do
  if [ ! -e "${t}" ]; then
    echo "必要なものが無い: ${t}"
    exit 77
  fi
done
command -v git >/dev/null 2>&1 || { echo "git が無い"; exit 77; }

D="$(mktemp -d)"
trap 'rm -rf "${D}"' EXIT

fail=0
ng() { echo "NG: $*"; fail=1; }

# 準備 S
(
  cp -R "${ROOT}/Daihon/examples/v2" "${D}/app" && cd "${D}/app" || exit 1
  printf '\n[commit]\nspikes = true\n' >> .daihon.toml || exit 1
  echo base > memo.txt && git init -q -b dev && git add -A \
    && git -c user.name=t -c user.email=t@example.invalid commit -qm base
) || { echo "NG: 準備（見本の写しと git の初期化）に失敗した"; exit 1; }

cat > "${D}/fake.sh" <<'EOF'
cat > /dev/null
mkdir -p prototypes/global-hotkey/out
echo "# global-hotkey prototype" > prototypes/global-hotkey/README.md
echo "out/" > prototypes/global-hotkey/.gitignore
echo "big" > prototypes/global-hotkey/out/big.bin
r="${FAKE_RESULT:-go}"
echo "KANTOKU_SPIKE_RESULT: ${r}"
if [ "${r}" = "no_go" ]; then
  echo "KANTOKU_SPIKE_CRITERION: p1 unmet"
else
  echo "KANTOKU_SPIKE_CRITERION: p1 met"
fi
echo "KANTOKU_SPIKE_EVIDENCE: 偽の強いモデルで試した"
EOF

cd "${D}/app" || { echo "NG: 写しに入れない"; exit 1; }
export PATH="${ROOT}/.tools/bin:${PATH}" KANTOKU_STATE_DIR="${D}/ks" KANTOKU_DB_PATH="${D}/k.db" \
  KANTOKU_STRONG_MODEL="cmd:sh ${D}/fake.sh" \
  GIT_AUTHOR_NAME=runner GIT_AUTHOR_EMAIL=runner@example.invalid \
  GIT_COMMITTER_NAME=runner GIT_COMMITTER_EMAIL=runner@example.invalid

# 1 回目: 動いているプロセス（このシェル）の印
mkdir -p .kantoku
printf '{"pid":%s,"scenario":"x","started_at":"2026-12-08T00:00:00+09:00","ends_by":"2099-01-01T00:00:00+09:00"}\n' $$ > .kantoku/auto-fix-running.json
kantoku spike run global-hotkey --force > "${D}/out1.txt" 2>&1
exit1=$?
echo "exit1=${exit1}"
count1="$(git rev-list --count HEAD 2>&1)"
echo "count1=${count1}"

[ "${exit1}" = "0" ] || ng "1 回目の exit=${exit1}（0 でない）"
[ "${count1}" = "1" ] || ng "1 回目のあとの commit の数が ${count1}（1 のままでない）"
for want in "修正ループ" "git commit" "daihon/state/spikes/global-hotkey.json"; do
  grep -qF -- "${want}" "${D}/out1.txt" || ng "out1.txt に「${want}」が無い"
done

# 2 回目: 終わったプロセスの番号の印（古い印）
sh -c 'exit 0' & wait $!; DEAD=$!
printf '{"pid":%s,"scenario":"x","started_at":"2026-12-08T00:00:00+09:00","ends_by":"2099-01-01T00:00:00+09:00"}\n' "${DEAD}" > .kantoku/auto-fix-running.json
kantoku spike run global-hotkey --force > "${D}/out2.txt" 2>&1
exit2=$?
echo "exit2=${exit2}"
count2="$(git rev-list --count HEAD 2>&1)"
echo "count2=${count2}"
git show --name-only --format= HEAD > "${D}/files.txt" 2>&1

[ "${exit2}" = "0" ] || ng "2 回目の exit=${exit2}（0 でない）"
[ "${count2}" = "2" ] || ng "2 回目のあとの commit の数が ${count2}（2 でない）"
grep -qxF "daihon/state/spikes/global-hotkey.json" "${D}/files.txt" \
  || ng "HEAD の commit のファイルに daihon/state/spikes/global-hotkey.json が無い: $(tr '\n' ' ' < "${D}/files.txt" | cut -c1-300)"
outside="$(grep -v '^$' "${D}/files.txt" | grep -v -e '^daihon/' -e '^prototypes/global-hotkey/' | tr '\n' ' ')"
[ -z "${outside}" ] || ng "HEAD の commit に daihon/ と prototypes/global-hotkey/ の外のファイルがある: $(printf '%s' "${outside}" | cut -c1-300)"

if [ "${fail}" != "0" ]; then
  echo "--- out1.txt ---"; head -c 1500 "${D}/out1.txt"; echo
  echo "--- out2.txt ---"; head -c 1500 "${D}/out2.txt"; echo
  exit 1
fi
echo "OK: 印が生きているあいだは commit せずコマンドを出し、古い印では結果と箱だけを commit した"
exit 0
