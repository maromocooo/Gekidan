#!/usr/bin/env bash
# daihon-check: spike-first/s2-c2
# def-hash: sha256:3b8f221ffc77e5412f173c8c8a980d852dc0d56469bd542c4e7586efcc78ac82
# kantoku spike run で先に片づける global-hotkey が走り、結果・根拠・試作の場所が記録され、
# prototypes/global-hotkey に試作が残るか。
# 再実行では本物の強いモデル（claude）の代わりに、Kantoku の差し替え口
# KANTOKU_STRONG_MODEL=cmd:<コマンド> で決め打ちの偽の強いモデルを差す
# （試作を prototypes/global-hotkey/ に置き、KANTOKU_SPIKE_* の行で答える）。
set -u
export PATH="${HOME}/Gekidan/.tools/bin:${HOME}/.cargo/bin:${PATH}"

src="${HOME}/Gekidan/Daihon/examples/v2"
if ! command -v kantoku >/dev/null 2>&1; then
  echo "kantoku が見つからないので実行できない"; exit 77
fi
if [ ! -d "${src}" ]; then
  echo "見本 Daihon/examples/v2 が見つからないので実行できない"; exit 77
fi

mkdir -p "${HOME}/Gekidan/.tmp"
d="$(mktemp -d "${HOME}/Gekidan/.tmp/verify-spike-first-s2c2.XXXXXX")"
trap 'rm -rf "${d}"' EXIT
w="${d}/try-spike-run"
cp -R "${src}" "${w}" || { echo "NG: 見本を写せない"; exit 1; }

# 偽の強いモデル（カレントディレクトリは Kantoku が渡す試すためのフォルダ）
fake="${d}/fake-strong.sh"
cat > "${fake}" <<'EOF'
#!/bin/sh
cat > /dev/null
mkdir -p prototypes/global-hotkey
printf '# global-hotkey の試作\n再現: ./hotkey.sh を起動して ctrl+alt+r を押す\n' > prototypes/global-hotkey/README.md
printf '#!/bin/sh\necho "received ctrl+alt+r"\n' > prototypes/global-hotkey/hotkey.sh
echo 'KANTOKU_SPIKE_RESULT: go'
echo 'KANTOKU_SPIKE_CRITERION: p1 met'
echo 'KANTOKU_SPIKE_CRITERION: p2 met'
echo 'KANTOKU_SPIKE_CRITERION: p3 untested'
echo 'KANTOKU_SPIKE_EVIDENCE: 試作の常駐プロセスで ctrl+alt+r を受け取れた（決め打ちの偽の強いモデル）'
EOF
chmod +x "${fake}"

cd "${w}" || exit 1
git init -q && git add -A \
  && git -c user.name=verify -c user.email=verify@example.invalid commit -qm base \
  || { echo "NG: git の準備に失敗した"; exit 1; }

out="$(KANTOKU_STRONG_MODEL="cmd:${fake}" kantoku spike run --root . 2>&1)"
code=$?
printf '%s\n' "${out}"
if [ "${code}" -ne 0 ]; then
  echo "NG: kantoku spike run が終了コード ${code} で終わった"; exit 1
fi

st="daihon/state/spikes/global-hotkey.json"
if [ ! -f "${st}" ]; then
  echo "NG: 状態のファイル ${st} ができていない（global-hotkey が走っていない）"; exit 1
fi
cat "${st}"
echo "--- ls prototypes/global-hotkey"
ls prototypes/global-hotkey

if command -v jq >/dev/null 2>&1; then
  result="$(jq -r '.result // empty' "${st}")"
  evidence="$(jq -r '(.evidence | if type == "object" then (.summary // "") elif type == "string" then . else "" end) // empty' "${st}")"
  box="$(jq -r '.box // empty' "${st}")"
else
  result="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get("result") or "")' "${st}")"
  evidence="$(python3 -c 'import json,sys
e=json.load(open(sys.argv[1])).get("evidence")
print((e.get("summary") or "") if isinstance(e,dict) else (e or ""))' "${st}")"
  box="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get("box") or "")' "${st}")"
fi

case "${result}" in
  go|conditional|no_go) ;;
  *) echo "NG: 状態のファイルの result が go・conditional・no_go のどれでもない（${result}）"; exit 1 ;;
esac
if [ -z "${evidence}" ]; then
  echo "NG: 状態のファイルに根拠（evidence）が記録されていない"; exit 1
fi
case "${box}" in
  prototypes/global-hotkey|prototypes/global-hotkey/) ;;
  *) echo "NG: 状態のファイルの試作の場所（box）が prototypes/global-hotkey でない（${box}）"; exit 1 ;;
esac
if [ ! -d prototypes/global-hotkey ] || [ -z "$(ls -A prototypes/global-hotkey)" ]; then
  echo "NG: prototypes/global-hotkey に試作が残っていない"; exit 1
fi
echo "OK: global-hotkey が走り、result=${result}、evidence と box=${box} が記録され、試作が残っている"
exit 0
