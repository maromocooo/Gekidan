#!/usr/bin/env bash
# daihon-check: gekidan-ask/s4-c2
# def-hash: sha256:fc30de411c004066f69ae8583debda501d62122887114f9407ceccf72a71cb03
# --help の一覧に ask があり approve・check が無い。何も変えない代役で頼むと、changes と enqueued が空で、git status も変わらない。
set -u

if [ -n "${GEKIDAN_INSIDE_RUN:-}" ]; then
  echo "GEKIDAN_INSIDE_RUN が空でないので、印の無いシェルが要るこのチェックは確かめられない（ask は印があると断る）"
  exit 77
fi
for c in jq git cargo; do
  if ! command -v "${c}" >/dev/null 2>&1; then
    echo "${c} が見つからないので確かめられない"
    exit 77
  fi
done

ROOT="$(pwd)"
for t in kantoku sakka daihon; do
  if [ ! -x "${ROOT}/.tools/bin/${t}" ]; then
    echo "${ROOT}/.tools/bin/${t} が無いので確かめられない"
    exit 77
  fi
done

# 準備 G（gekidan は自分用の置き場 .tmp/gekidan-target でビルドする）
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
export GEKIDAN_HOME="${D}/home" KANTOKU_STATE_DIR="${D}/ks" KANTOKU_DB_PATH="${D}/k.db" PATH="${ROOT}/.tools/bin:${PATH}"

cp -R Daihon/examples/v2 "${D}/app" && cd "${D}/app" && git init -q -b dev \
  && git config user.name t && git config user.email t@example.invalid \
  && printf '.daihon/\n.kantoku/\n' > .gitignore && git add -A && git commit -qm base
if [ $? -ne 0 ]; then
  echo "NG: 試験用のプロジェクト \$D/app の準備に失敗した"
  exit 1
fi
if ! "${G}" project add "${D}/app" --name app > "${D}/add.txt" 2>&1; then
  echo "NG: gekidan project add が失敗した: $(head -c 300 "${D}/add.txt" | tr '\n' ' ')"
  exit 1
fi

fail=0
ng() { echo "NG: $1"; fail=1; }

status_before="$(git -C "${D}/app" status --porcelain)"

"${G}" --help > "${D}/help.txt" 2>&1
help_code=$?
# サブコマンドの一覧（「gekidan <サブコマンド>」の形の行）の 2 語目
subs="$(awk '$1 == "gekidan" && $2 ~ /^[a-z][a-z-]*$/ { print $2 }' "${D}/help.txt" | sort -u)"
if [ "${help_code}" -ne 0 ]; then
  ng "gekidan --help の終了コードが ${help_code}: $(head -c 300 "${D}/help.txt" | tr '\n' ' ')"
fi
printf '%s\n' "${subs}" | grep -qx 'ask' || ng "--help のサブコマンドの一覧に ask が無い（一覧: $(printf '%s' "${subs}" | tr '\n' ' ')）"
printf '%s\n' "${subs}" | grep -qx 'approve' && ng "--help のサブコマンドの一覧に approve がある"
printf '%s\n' "${subs}" | grep -qx 'check' && ng "--help のサブコマンドの一覧に check がある"

# 何も変えずに終わる代役
printf 'exit 0\n' > "${D}/agent.sh"

SAKKA_AGENT_ONESHOT_CMD="sh ${D}/agent.sh" "${G}" ask app "何もしない" --json > "${D}/out.json" 2> "${D}/err.txt"
ask_code=$?

status_after="$(git -C "${D}/app" status --porcelain)"

if ! jq -e 'type == "object"' "${D}/out.json" > /dev/null 2>&1; then
  ng "out.json が JSON のオブジェクトとして読めない（終了コード ${ask_code}）: $(head -c 200 "${D}/out.json" | tr '\n' ' ') / $(head -c 200 "${D}/err.txt" | tr '\n' ' ')"
else
  jq -e '.changes == []' "${D}/out.json" > /dev/null 2>&1 \
    || ng "out.json の .changes が空の配列でない: $(jq -c '.changes' "${D}/out.json" | head -c 200)"
  jq -e '.enqueued == []' "${D}/out.json" > /dev/null 2>&1 \
    || ng "out.json の .enqueued が空の配列でない: $(jq -c '.enqueued' "${D}/out.json" | head -c 200)"
fi

if [ "${status_before}" != "${status_after}" ]; then
  ng "2 回の git status --porcelain の出力が違う（前: $(printf '%s' "${status_before}" | tr '\n' ' ') / 後: $(printf '%s' "${status_after}" | tr '\n' ' ')）"
fi

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
echo "OK: --help の一覧に ask があり approve・check は無い。何も変えない頼みで changes と enqueued は空、git status も同じ（ask の終了コード ${ask_code}）"
exit 0
