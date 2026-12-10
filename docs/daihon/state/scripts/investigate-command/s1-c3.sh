#!/usr/bin/env bash
# daihon-check: investigate-command/s1-c3
# def-hash: sha256:c2de9e037bda56f7a2d274e15913b77a221a45305b9bcc848351d983a3c11480
# KANTOKU_INVESTIGATOR なしで kantoku investigate を呼び、既定の Claude Code（偽の claude）が読むだけの呼び方で呼ばれ、答えと断られた操作の数を受け取ることを確かめる。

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
WP="$(cd "${T}/w" && pwd -P)"
printf '{"tool_sources":["%s"],"timeout":"30s"}\n' "${TS}" > "${T}/s/investigate.json"

# 偽の claude
mkdir -p "${T}/bin"
cat > "${T}/bin/claude" <<EOF
#!/bin/sh
T="${T}"
EOF
cat >> "${T}/bin/claude" <<'EOF'
echo call >> "${T}/claude.calls"
n=$(wc -l < "${T}/claude.calls" | tr -d ' ')
: > "${T}/claude.args.${n}"
for a in "$@"; do
  printf '%s\n' "${a}" >> "${T}/claude.args.${n}"
done
pwd -P > "${T}/claude.cwd"
cat > "${T}/claude.prompt"
echo '{"type":"system"}'
printf '{"type":"result","structured_output":{"cause":"tool","kind":"lint-overmatch","diagnosis":"INV-DIAG-3e1 %s/inv-x-9","evidence":"EVI-1","how_to_confirm":"HOW-1","fix_target":"FIX-1","request":"REQ-7a2","check_proposal":"CHK-1","outlook":"OUT-1","overreach":"OVR-5c","refused":"REF-9d"},"permission_denials":[{"tool_name":"Read"},{"tool_name":"Grep"}]}\n' "${HOME}"
EOF
chmod +x "${T}/bin/claude"

PATH="${T}/bin:${PATH}" DAIHON_AGENT=caller-x kantoku investigate session-handoff > "${T}/out.txt" 2>&1
code=$?
echo "exit=${code}"

fail=0
ng() { echo "NG: $*"; fail=1; }

[ "${code}" = 0 ] || ng "kantoku investigate の終了コードが ${code}（0 でない）: $(head -n 3 "${T}/out.txt" | tr '\n' ' ')"

calls=0
[ -f "${T}/claude.calls" ] && calls=$(wc -l < "${T}/claude.calls" | tr -d ' ')
[ "${calls}" = 1 ] || ng "claude.calls が ${calls} 行（ちょうど 1 行でない）"

a="${T}/claude.args.1"
if [ ! -f "${a}" ]; then
  ng "claude.args.1 が無い（偽の claude が呼ばれていない）"
else
  grep -qxF -- '-p' "${a}" || ng "claude.args.1 に -p の行が無い"
  grep -qxF -- '--restricted' "${a}" || ng "claude.args.1 に --restricted の行が無い"
  grep -qxF -- "${TS}" "${a}" || ng "claude.args.1 に toolsrc の場所（${TS}）の行が無い"
  nxt=$(awk 'f { print; exit } $0 == "--tools" { f = 1 }' "${a}")
  if ! grep -qxF -- '--tools' "${a}"; then
    ng "claude.args.1 に --tools の行が無い"
  else
    case "${nxt}" in
      *Read*) : ;;
      *) ng "--tools の次の行（${nxt}）に Read が無い" ;;
    esac
    for w in Write Edit Bash; do
      case "${nxt}" in
        *"${w}"*) ng "--tools の次の行（${nxt}）に ${w} がある" ;;
      esac
    done
  fi
  grep -qF -- 'check_proposal' "${a}" || ng "claude.args.1 に check_proposal の行が無い（答えの型が渡っていない）"
fi

cwd=$(cat "${T}/claude.cwd" 2>/dev/null)
[ "${cwd}" = "${WP}" ] || ng "claude.cwd が「${cwd}」（${WP} でない）"

grep -qF -- '読むだけ' "${T}/claude.prompt" 2>/dev/null || ng "claude.prompt に「読むだけ」が無い"

for s in '道具の側' 'REQ-7a2' '断られた操作: 2 件'; do
  grep -qF -- "${s}" "${T}/out.txt" || ng "out.txt に「${s}」が無い"
done

f=$(ls -1 "${T}/w/.kantoku/investigations/"*.json 2>/dev/null | head -n 1)
if [ -z "${f}" ]; then
  ng ".kantoku/investigations/ に全文のファイルが無い"
else
  st=$(jq -r .status "${f}" 2>/dev/null)
  [ "${st}" = ok ] || ng "全文のファイルの status が「${st}」（ok でない）"
  dn=$(jq -r .denials "${f}" 2>/dev/null)
  [ "${dn}" = 2 ] || ng "全文のファイルの denials が「${dn}」（2 でない）"
  jq -c .args "${f}" 2>/dev/null | grep -qF -- '--restricted' || ng "全文のファイルの args に --restricted が無い"
fi

exit "${fail}"
