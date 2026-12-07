#!/usr/bin/env bash
# daihon-check: rehearsal/s2-c1
# def-hash: sha256:2617ee6c462231ecb7e605ff150169ac5da2de03b792b691b70cc7e61b5aa8a6
# kantoku: real-model
# --force で通し稽古を 1 回走らせ、結果が daihon status に今日の日時で出て、発見が from: yakusha で置かれ、相談のコマンドが案内される
set -u
export PATH="${HOME}/Gekidan/.tools/bin:${HOME}/Gekidan/.tools/node/bin:${HOME}/.cargo/bin:${PATH}"

src="${HOME}/Gekidan/Daihon/examples/v2"
cli_dir="${HOME}/Gekidan/Daihon/examples/sample-project"
if [ ! -d "${src}" ]; then echo "見本 Daihon/examples/v2 がないので実行できない"; exit 77; fi
if [ ! -x "${cli_dir}/sample-cli" ]; then echo "見本の試験台 CLI（sample-project/sample-cli）がないので実行できない"; exit 77; fi
for c in kantoku daihon python3 claude; do
  if ! command -v "${c}" >/dev/null 2>&1; then echo "${c} が見つからないので実行できない"; exit 77; fi
done

mkdir -p "${HOME}/Gekidan/.tmp"
d="$(mktemp -d "${HOME}/Gekidan/.tmp/verify-rehearsal-s2-c1.XXXXXX")"
trap 'rm -rf "${d}"' EXIT
w="${d}/try-rehearse"
cp -R "${src}" "${w}" || { echo "NG: 見本を写せない"; exit 1; }
cd "${w}" || exit 1
git init -q && git add -A && git -c user.name=verify -c user.email=verify@example.invalid commit -qm base \
  || { echo "NG: git の準備に失敗した"; exit 1; }

out="$(KANTOKU_STRONG_MODEL=claude PATH="${cli_dir}:${PATH}" kantoku rehearse --root . session-start --force 2>&1)"
code=$?
printf '%s\n' "${out}"

ok=0
if ! printf '%s\n' "${out}" | grep -qE '通し稽古 rh-[0-9]+-[0-9]+（session-start'; then
  echo "NG: 通し稽古の結果（通し稽古 rh-…（session-start …）が出ない（終了コード ${code}）"; ok=1
fi

# daihon status の session-start に、今日の日時の通し稽古の結果が出る
today="$(date +%Y-%m-%d)"
st="$(daihon status 2>&1)"
if ! printf '%s\n' "${st}" | grep -A1 -E '\] session-start ' | grep -qE '通し稽古: (辿り着けた|辿り着けなかった|中断)'; then
  echo "NG: daihon status の session-start に通し稽古の結果が出ない"; ok=1
fi
sj="$(daihon status --json 2>/dev/null)"
rh_at="$(printf '%s' "${sj}" | python3 -c '
import json, sys
d = json.load(sys.stdin)
for s in d.get("scenarios", []):
    if s.get("id") == "session-start":
        r = s.get("rehearsal") or {}
        if r.get("outcome"):
            print(r.get("at", ""))
' 2>/dev/null)"
case "${rh_at}" in
  "${today}"T*) : ;;
  *) echo "NG: daihon status の session-start の通し稽古の日時が今日（${today}）でない（${rh_at:-なし}）"; ok=1 ;;
esac

# 発見があれば、from: yakusha のファイルができ、sakka consult --finding <id> が案内される
ids="$(printf '%s\n' "${out}" | sed -n 's/^ *発見 \(f-[A-Za-z0-9_-]*\)（.*/\1/p')"
for id in ${ids}; do
  f="daihon/state/findings/${id}.json"
  if [ ! -f "${f}" ]; then
    echo "NG: 発見 ${id} のファイル（${f}）がない"; ok=1; continue
  fi
  from="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get("from",""))' "${f}" 2>/dev/null)"
  if [ "${from}" != "yakusha" ]; then echo "NG: 発見 ${id} の from が yakusha でない（${from}）"; ok=1; fi
  if ! printf '%s\n' "${out}" | grep -qF "sakka consult --finding ${id}"; then
    echo "NG: 出力に sakka consult --finding ${id} が案内されない"; ok=1
  fi
done
exit "${ok}"
