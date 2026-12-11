#!/usr/bin/env bash
# daihon-check: stuck-id-steady/s2-c1
# def-hash: sha256:f46fc28bcfe6282cbee619c7d45c0bf7241925505b3d16524181bad3d0d677f7
# 見本を写して準備 H で session-handoff/s1-c1 を除き、session-start/s1-c2（list）だけ落ちる偽の sample-cli で
# session-start を 2 回見張って仕分けていない「止まっている」の発見 F を作る。続けて session-handoff の修正ループを
# 2 回（2 回目は --json）回し、err.txt に F・session-start・「新しい知らせは出していない」を含む行がちょうど 1 行、
# out.json に F があり、session-start-stuck の発見が 1 つのままかを確かめる。
set -u

export PATH="${HOME}/Gekidan/.tools/bin:${HOME}/.cargo/bin:${PATH}"

example="${HOME}/Gekidan/Daihon/examples/v2"
sample="${HOME}/Gekidan/Daihon/examples/sample-project/sample-cli"
[ -d "${example}" ] || { echo "試験台の見本（Daihon/examples/v2）が無いので実行できない"; exit 77; }
[ -x "${sample}" ] || { echo "試験台の sample-cli が無いので実行できない"; exit 77; }
for c in kantoku jq git awk; do
  command -v "${c}" >/dev/null 2>&1 || { echo "${c} が見つからないので実行できない"; exit 77; }
done

if [ -d "${HOME}/Gekidan/.tmp" ]; then
  d="$(mktemp -d "${HOME}/Gekidan/.tmp/stuck-id-s2c1.XXXXXX")"
else
  d="$(mktemp -d)"
fi
trap 'rm -rf "${d}"' EXIT

work="${d}/try-stuck-id-fix"
bin="${d}/stuck-id-bin2"
mkdir -p "${d}/h" "${bin}"

cp -R "${example}" "${work}" || { echo "NG: 見本を写せない"; exit 1; }
cd "${work}" || { echo "NG: 写した先に入れない"; exit 1; }

# 準備 H: session-handoff/s1-c1 を写しの定義・記録・再実行用スクリプトから除く（fix-verdict-all-auto の s2-c1 と同じ）
awk '/^- \[auto\] s1-c1:/{skip=1;next} skip&&/^  - /{next} {skip=0;print}' daihon/scenarios/session-handoff.md > "${d}/h/sh.md" \
  && cp "${d}/h/sh.md" daihon/scenarios/session-handoff.md \
  && jq 'del(.checks["s1-c1"])' daihon/state/scenarios/session-handoff.json > "${d}/h/sh.json" \
  && cp "${d}/h/sh.json" daihon/state/scenarios/session-handoff.json \
  && rm -f daihon/state/scripts/session-handoff/s1-c1.sh \
  || { echo "NG: 準備 H に失敗した"; exit 1; }

git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base \
  || { echo "NG: 写した先で git の準備ができない"; exit 1; }
mkdir -p .kantoku
printf '%s\n' '{"stuck": {"enabled": true, "unresolved_minutes": 0}}' > .kantoku/notices.json

# 偽の sample-cli: list だけ終了コード 1、ほかは本物に渡す
cat > "${bin}/sample-cli" <<EOF
#!/bin/sh
if [ "\${1:-}" = "list" ]; then
  exit 1
fi
exec "${sample}" "\$@"
EOF
chmod +x "${bin}/sample-cli"

i=1
while [ "${i}" -le 2 ]; do
  PATH="${bin}:${PATH}" kantoku watch --root . --once --scenario session-start --force --no-model >/dev/null 2>&1
  i=$((i + 1))
done

F="$(ls daihon/state/findings 2>/dev/null | grep 'session-start-stuck' | head -n 1)"
F="${F%.json}"
if [ -z "${F}" ]; then
  echo "NG: session-start を 2 回見張っても session-start-stuck の発見ができない"
  exit 1
fi
echo "F=${F}"

SAMPLE_CLI_FULL=1 PATH="${bin}:${PATH}" kantoku fix --root . --scenario session-handoff --yes --no-model --max-retries 1 \
  --worker "cmd:touch fixed.txt" > out.txt 2> err.txt
echo "1 回目の修正ループの終了コード: $?"
SAMPLE_CLI_FULL=1 PATH="${bin}:${PATH}" kantoku fix --root . --scenario session-handoff --yes --no-model --max-retries 1 \
  --worker "cmd:touch fixed.txt" --json > out.json 2> err2.txt
echo "2 回目（--json）の修正ループの終了コード: $?"

nfind="$(ls daihon/state/findings 2>/dev/null | grep -c 'session-start-stuck')"

ng=0

nline="$(grep -cF -- "${F}" err.txt)"
if [ "${nline}" != "1" ]; then
  echo "NG: err.txt に ${F} を含む行がちょうど 1 行でなく ${nline} 行あった"
  ng=1
else
  line="$(grep -F -- "${F}" err.txt)"
  echo "err.txt の行: ${line}"
  case "${line}" in
    *session-start*) ;;
    *) echo "NG: err.txt の ${F} を含む行に session-start が無い: ${line}"; ng=1 ;;
  esac
  case "${line}" in
    *新しい知らせは出していない*) ;;
    *) echo "NG: err.txt の ${F} を含む行に「新しい知らせは出していない」が無い: ${line}"; ng=1 ;;
  esac
fi

if ! grep -qF -- "${F}" out.json; then
  echo "NG: out.json に ${F} が無い"
  ng=1
fi

if [ "${nfind}" != "1" ]; then
  echo "NG: 修正ループのあと、session-start-stuck の発見が 1 でなく ${nfind} だった（$(ls daihon/state/findings 2>/dev/null | grep 'session-start-stuck' | tr '\n' ' ')）"
  ng=1
fi

if [ "${ng}" -eq 0 ]; then
  echo "OK: err.txt に ${F} と session-start と「新しい知らせは出していない」の行が 1 行、out.json に ${F}、発見は 1 つのまま"
fi
exit "${ng}"
