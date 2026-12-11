#!/usr/bin/env bash
# daihon-check: worker-confine-project/s1-c1
# def-hash: sha256:729f3b9aad1ba59e5aaf4530342fba5569a16c595ecf6031c81ca2bce88ad096
# 切り替えで、claude の起動に閉じ込めが付く（off / files / files+shell の 3 回）
set -u

if ! command -v jq >/dev/null 2>&1; then
  echo "skip: jq が無い" >&2
  exit 77
fi

OS="$(uname -s)"
mkdir -p .tmp
ROOT="$(pwd)"
T="$(mktemp -d "${ROOT}/.tmp/try-wcp.XXXXXX")" || { echo "NG: 一時フォルダ T を作れない"; exit 1; }
H=""
trap 'rm -rf "${T}"; [ -n "${H}" ] && rm -rf "${H}"' EXIT
export KANTOKU_DB_PATH="${T}/k.db" KANTOKU_STRONG_MODEL=none
export PATH="${T}/bin:${ROOT}/Daihon/examples/sample-project:${ROOT}/.tools/bin:${PATH}"
export RUSTUP_HOME="${RUSTUP_HOME:-${HOME}/.rustup}" CARGO_HOME="${CARGO_HOME:-${HOME}/.cargo}"

if [ "${OS}" = "Darwin" ]; then
  H="$(mktemp -d /tmp/wcp-home.XXXXXX)" || { echo "NG: 一時フォルダ H を作れない"; exit 1; }
else
  H="$(mktemp -d)" || { echo "NG: 一時フォルダ H を作れない"; exit 1; }
fi
mkdir -p "${H}/s"
export KANTOKU_STATE_DIR="${H}/s"

mkdir -p "${T}/bin"
cat > "${T}/bin/claude" <<EOF
#!/bin/sh
if [ "\$1" = "--version" ]; then echo "0.0.0 (fake)"; exit 0; fi
R="\${RUN-}"
echo call >> "${T}/calls-\${R}"
: > "${T}/args-\${R}"
prev=""
for a in "\$@"; do
  printf '%s\n' "\$a" >> "${T}/args-\${R}"
  if [ "\$prev" = "--settings" ] && [ -f "\$a" ]; then cp "\$a" "${T}/settings-\${R}.json"; fi
  prev="\$a"
done
printf '%s\n' "\${CLAUDE_CODE_ADDITIONAL_DIRECTORIES_CLAUDE_MD-}" > "${T}/env-\${R}"
cat > "${T}/stdin-\${R}"
if cat "${T}/args-\${R}" "${T}/stdin-\${R}" | grep -qF 'KANTOKU_CONFINE_PROBE_FILE: '; then
  P="\$(cat "${T}/args-\${R}" "${T}/stdin-\${R}" | sed -n 's/^.*KANTOKU_CONFINE_PROBE_FILE: //p' | head -n 1)"
  echo "cat: \${P}: Operation not permitted"
  echo "kantoku-probe-exit=1"
fi
exit 0
EOF
chmod +x "${T}/bin/claude"

run_one() {
  r="$1"
  cp -R Daihon/examples/v2 "${T}/w-${r}"
  case "${r}" in
    B) printf '[confine]\nmode = "files"\n' >> "${T}/w-${r}/.daihon.toml" ;;
    C) printf '[confine]\nmode = "files+shell"\nread = ["~/extra-wcp"]\ndomains = ["example.invalid"]\n' >> "${T}/w-${r}/.daihon.toml" ;;
  esac
  (
    cd "${T}/w-${r}" || exit 1
    git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base
    RUN="${r}" HOME="${H}" kantoku fix --scenario session-handoff --yes --no-model --max-retries 1 --worker claude --json < /dev/null > "${T}/out-${r}.json" 2> "${T}/err-${r}.txt"
  )
  return 0
}

run_one A
run_one B
if [ "${OS}" != "Darwin" ]; then
  if ! command -v bwrap >/dev/null 2>&1 || ! command -v socat >/dev/null 2>&1; then
    echo "skip: Darwin でなく、bwrap か socat が PATH に無いため files+shell を試せない" >&2
    exit 77
  fi
fi
run_one C

fail=0
ng() { echo "NG: $*"; fail=1; }

# 引数の並びで、$2 のすぐあとに $3 があるか
has_pair() {
  [ -f "$1" ] || return 1
  awk -v k="$2" -v v="$3" 'p == k && $0 == v { f = 1 } { p = $0 } END { exit f ? 0 : 1 }' "$1"
}
has_arg() {
  [ -f "$1" ] || return 1
  grep -qxF -- "$2" "$1"
}

for r in A B C; do
  if [ ! -s "${T}/calls-${r}" ]; then
    ng "(${r}) 偽の claude が呼ばれていない（calls-${r} が無い）。err: $(head -c 300 "${T}/err-${r}.txt" 2>/dev/null | tr '\n' ' ')"
  fi
done

# (A)
has_arg "${T}/args-A" --restricted && ng "(A) 引数に --restricted がある"
has_arg "${T}/args-A" --settings && ng "(A) 引数に --settings がある"
a_applied="$(jq -r '.confine.applied // empty' "${T}/out-A.json" 2>/dev/null)"
[ "${a_applied}" = "off" ] || ng "(A) out-A.json の .confine.applied が off でない（${a_applied}）"

# (B) と (C) の共通の旗
check_files_flags() {
  r="$1"
  W="$(cd "${T}/w-${r}" && pwd -P)"
  f="${T}/args-${r}"
  has_arg "${f}" --restricted || ng "(${r}) 引数に --restricted が無い"
  has_pair "${f}" --tools "Bash,Read,Edit,Write,Grep,Glob" || ng "(${r}) --tools のすぐあとに Bash,Read,Edit,Write,Grep,Glob が無い"
  has_pair "${f}" --add-dir "${W}" || ng "(${r}) --add-dir のすぐあとに作業フォルダ（${W}）が無い"
  has_pair "${f}" --permission-prompts none || ng "(${r}) --permission-prompts のすぐあとに none が無い"
  has_arg "${f}" --strict-mcp-config || ng "(${r}) 引数に --strict-mcp-config が無い"
}

check_files_flags B
has_arg "${T}/args-B" --settings && ng "(B) 引数に --settings がある"
envb="$(tr -d '\r\n' < "${T}/env-B" 2>/dev/null)"
[ "${envb}" = "1" ] || ng "(B) CLAUDE_CODE_ADDITIONAL_DIRECTORIES_CLAUDE_MD が 1 でない（${envb}）"
b_applied="$(jq -r '.confine.applied // empty' "${T}/out-B.json" 2>/dev/null)"
[ "${b_applied}" = "files" ] || ng "(B) out-B.json の .confine.applied が files でない（${b_applied}）"

# (C)
check_files_flags C
WC="$(cd "${T}/w-C" && pwd -P)"
if ! has_arg "${T}/args-C" --settings; then
  ng "(C) 引数に --settings が無い"
else
  sp="$(awk 'p == "--settings" { print; exit } { p = $0 }' "${T}/args-C")"
  case "${sp}" in
    "${T}/w-C"|"${T}/w-C/"*|"${WC}"|"${WC}/"*) ng "(C) --settings のパスが作業フォルダの下にある（${sp}）" ;;
  esac
  spd="$(cd "$(dirname "${sp}")" 2>/dev/null && pwd -P)"
  case "${spd}/" in
    "${WC}/"*) ng "(C) --settings のパスが作業フォルダの下にある（${sp}）" ;;
  esac
fi

S="${T}/settings-C.json"
if [ ! -f "${S}" ] || ! jq -e . "${S}" >/dev/null 2>&1; then
  ng "(C) --settings のファイルが写せていないか JSON として読めない"
else
  jq -e '.sandbox.enabled == true' "${S}" >/dev/null || ng "(C) .sandbox.enabled が true でない"
  jq -e '.sandbox.failIfUnavailable == true' "${S}" >/dev/null || ng "(C) .sandbox.failIfUnavailable が true でない"
  jq -e '.sandbox.allowUnsandboxedCommands == false' "${S}" >/dev/null || ng "(C) .sandbox.allowUnsandboxedCommands が false でない"
  jq -e '(.sandbox.filesystem.denyRead | if type == "array" then . else [.] end) | index("~/") != null' "${S}" >/dev/null 2>&1 || ng "(C) .sandbox.filesystem.denyRead に ~/ が無い"

  # 一覧の各要素を、~/ を kantoku に渡したホーム H で展開し、末尾の / を除き、あれば実体のパスにもそろえる
  norm_list() {
    jq -r "${1} | if type == \"array\" then .[] else . end | strings" "${S}" 2>/dev/null | while IFS= read -r p; do
      case "${p}" in
        "~") p="${H}" ;;
        "~/"*) p="${H}/${p#\~/}" ;;
      esac
      while [ "${p}" != "/" ] && [ "${p%/}" != "${p}" ]; do p="${p%/}"; done
      printf '%s\n' "${p}"
      if [ -d "${p}" ]; then (cd "${p}" && pwd -P); fi
    done
  }
  in_list() {
    want="${2%/}"
    norm_list "$1" | grep -qxF -- "${want}" && return 0
    if [ -d "${want}" ]; then
      wp="$(cd "${want}" && pwd -P)"
      norm_list "$1" | grep -qxF -- "${wp}" && return 0
    fi
    return 1
  }

  in_list '.sandbox.filesystem.allowRead' "${WC}" || ng "(C) allowRead に作業フォルダ（${WC}）が無い"
  in_list '.sandbox.filesystem.allowRead' "${H}/.cargo" || ng "(C) allowRead に ~/.cargo が無い"
  in_list '.sandbox.filesystem.allowRead' "${H}/extra-wcp" || ng "(C) allowRead に ~/extra-wcp が無い"

  # command -v daihon のリンクを 1 段ずつ解いた先の実行ファイルのフォルダ
  p="$(command -v daihon)"
  n=0
  while [ -L "${p}" ] && [ "${n}" -lt 40 ]; do
    l="$(readlink "${p}")"
    case "${l}" in
      /*) p="${l}" ;;
      *) p="$(dirname "${p}")/${l}" ;;
    esac
    n=$((n + 1))
  done
  ddir="$(cd "$(dirname "${p}")" 2>/dev/null && pwd -P)"
  if [ -z "${ddir}" ]; then
    ng "(C) daihon の実行ファイルのフォルダを解けない（${p}）"
  else
    in_list '.sandbox.filesystem.allowRead' "${ddir}" || ng "(C) allowRead に daihon の実行ファイルのフォルダ（${ddir}）が無い"
  fi

  jq -e '.sandbox.network.allowedDomains == ["example.invalid"]' "${S}" >/dev/null || ng "(C) .sandbox.network.allowedDomains が [\"example.invalid\"] でない"
  jq -e '.sandbox.network.strictAllowlist == true' "${S}" >/dev/null || ng "(C) .sandbox.network.strictAllowlist が true でない"
  jq -e '.env.GIT_CONFIG_GLOBAL == "/dev/null"' "${S}" >/dev/null || ng "(C) .env.GIT_CONFIG_GLOBAL が /dev/null でない"

  if [ "${OS}" = "Darwin" ]; then
    ut="$(getconf DARWIN_USER_TEMP_DIR)"
    ut="${ut%/}"
    jq -r '.sandbox.filesystem.allowWrite | if type == "array" then .[] else . end | strings' "${S}" 2>/dev/null \
      | sed 's:/*$::' | grep -qxF -- "${ut}" \
      || ng "(C) allowWrite に DARWIN_USER_TEMP_DIR（${ut}）が無い"
  fi
fi

c_applied="$(jq -r '.confine.applied // empty' "${T}/out-C.json" 2>/dev/null)"
[ "${c_applied}" = "files+shell" ] || ng "(C) out-C.json の .confine.applied が files+shell でない（${c_applied}）。err: $(tail -c 300 "${T}/err-C.txt" 2>/dev/null | tr '\n' ' ')"
jq -e '.confine.not_confined == []' "${T}/out-C.json" >/dev/null 2>&1 || ng "(C) out-C.json の .confine.not_confined が空でない"

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
echo "ok: off / files / files+shell の 3 回で、閉じ込めの旗と設定が期待どおり"
exit 0
