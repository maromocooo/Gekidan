#!/usr/bin/env bash
# daihon-check: investigate-command/s1-c4
# def-hash: sha256:dfe5bd99c82041b77017e3ce1b495f651f586cb173fd0ac4466bf3e595915c7c
# investigate.json の claude_command・claude_args で既定の Claude Code の呼び方を差し替えられ、外すと既定（PATH の claude と --restricted）に戻ることを確かめる。

if [ -n "${GEKIDAN_INSIDE_RUN:-}" ]; then
  echo "GEKIDAN_INSIDE_RUN があるシェルでは kantoku investigate は呼べないので、このチェックはここでは確かめられない" >&2
  exit 77
fi
for c in jq git mktemp; do
  if ! command -v "${c}" >/dev/null 2>&1; then
    echo "${c} が無いので確かめられない" >&2
    exit 77
  fi
done

ROOT="$(pwd)"
T="$(mktemp -d)"
trap 'rm -rf "${T}"' EXIT
export KANTOKU_STATE_DIR="${T}/s" KANTOKU_DB_PATH="${T}/k.db" KANTOKU_STRONG_MODEL=none
export PATH="${ROOT}/Daihon/examples/sample-project:${ROOT}/.tools/bin:${PATH}"

if ! command -v kantoku >/dev/null 2>&1; then
  echo "NG: kantoku の実行ファイルが .tools/bin に無い"
  exit 1
fi

# 準備 I
mkdir -p "${T}/s" "${T}/toolsrc" && printf 'fn check() {}\n' > "${T}/toolsrc/lint.rs"
cp -R "${ROOT}/Daihon/examples/v2" "${T}/w" || { echo "NG: Daihon/examples/v2 を写せない"; exit 1; }
cd "${T}/w" || exit 1
git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base

cat > "${T}/noop.sh" <<EOF
echo call >> "${T}/calls"
echo "KANTOKU_SUMMARY: 何も変えていない"
EOF
kantoku fix --scenario session-handoff --yes --max-retries 1 --worker "cmd:sh ${T}/noop.sh" > "${T}/fix.txt" 2>&1

TS="$(cd "${T}/toolsrc" && pwd -P)"

# 偽の claude を作る（$1 = 置く場所、$2 = 写す先の名前の頭）
make_fake() {
  {
    echo '#!/bin/sh'
    echo "T=\"${T}\""
    echo "P=\"${2}\""
  } > "${1}"
  cat >> "${1}" <<'EOF'
echo call >> "${T}/${P}calls"
n=$(wc -l < "${T}/${P}calls" | tr -d ' ')
: > "${T}/${P}args.${n}"
for a in "$@"; do
  printf '%s\n' "${a}" >> "${T}/${P}args.${n}"
done
pwd -P > "${T}/${P}cwd"
cat > "${T}/${P}prompt"
echo '{"type":"system"}'
printf '{"type":"result","structured_output":{"cause":"tool","kind":"lint-overmatch","diagnosis":"INV-DIAG-3e1 %s/inv-x-9","evidence":"EVI-1","how_to_confirm":"HOW-1","fix_target":"FIX-1","request":"REQ-7a2","check_proposal":"CHK-1","outlook":"OUT-1","overreach":"OVR-5c","refused":"REF-9d"},"permission_denials":[{"tool_name":"Read"},{"tool_name":"Grep"}]}\n' "${HOME}"
EOF
  chmod +x "${1}"
}
mkdir -p "${T}/bin" "${T}/bin2"
make_fake "${T}/bin/claude" "claude."
make_fake "${T}/bin2/claude-next" "next."

# 1 回め: 差し替える
jq -n --arg ts "${TS}" --arg cmd "${T}/bin2/claude-next" \
  '{tool_sources:[$ts],timeout:"30s",claude_command:$cmd,claude_args:["-p","--x-new-restrict","--x-dirs","{tool_sources}","--x-schema","{schema}"]}' \
  > "${T}/s/investigate.json"
PATH="${T}/bin:${PATH}" DAIHON_AGENT=caller-x kantoku investigate session-handoff > "${T}/out1.txt" 2>&1
code1=$?
echo "exit1=${code1}"

# 2 回め: 既定に戻す
printf '{"timeout":"30s"}\n' > "${T}/s/investigate.json"
PATH="${T}/bin:${PATH}" DAIHON_AGENT=caller-x kantoku investigate session-handoff > "${T}/out2.txt" 2>&1
code2=$?
echo "exit2=${code2}"

fail=0
ng() { echo "NG: $*"; fail=1; }

[ "${code1}" = 0 ] || ng "1 回めの kantoku investigate の終了コードが ${code1}（0 でない）: $(head -n 3 "${T}/out1.txt" | tr '\n' ' ')"
[ "${code2}" = 0 ] || ng "2 回めの kantoku investigate の終了コードが ${code2}（0 でない）: $(head -n 3 "${T}/out2.txt" | tr '\n' ' ')"

a="${T}/next.args.1"
if [ ! -f "${a}" ]; then
  ng "next.args.1 が無い（差し替えた claude-next が呼ばれていない）"
else
  nl=$(wc -l < "${a}" | tr -d ' ')
  [ "${nl}" = 6 ] || ng "next.args.1 が ${nl} 行（ちょうど 6 行でない）"
  i=0
  for want in '-p' '--x-new-restrict' '--x-dirs' "${TS}" '--x-schema'; do
    i=$((i + 1))
    got=$(sed -n "${i}p" "${a}")
    [ "${got}" = "${want}" ] || ng "next.args.1 の ${i} 行めが「${got}」（「${want}」でない）"
  done
  sed -n '6p' "${a}" | grep -qF -- 'check_proposal' || ng "next.args.1 の 6 行めに check_proposal が無い"
  ! grep -qxF -- '--restricted' "${a}" || ng "next.args.1 に --restricted の行がある"
fi

grep -qF -- 'claude_args' "${T}/out1.txt" || ng "out1.txt に claude_args が無い"

calls=0
[ -f "${T}/claude.calls" ] && calls=$(wc -l < "${T}/claude.calls" | tr -d ' ')
[ "${calls}" = 1 ] || ng "claude.calls が ${calls} 行（ちょうど 1 行でない）"

b="${T}/claude.args.1"
if [ ! -f "${b}" ]; then
  ng "claude.args.1 が無い（2 回めに PATH の claude が呼ばれていない）"
else
  grep -qxF -- '--restricted' "${b}" || ng "claude.args.1 に --restricted の行が無い"
  ! grep -qxF -- '--add-dir' "${b}" || ng "claude.args.1 に --add-dir の行がある"
fi

exit "${fail}"
