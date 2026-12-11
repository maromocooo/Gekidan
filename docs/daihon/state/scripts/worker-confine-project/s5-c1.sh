#!/usr/bin/env bash
# daihon-check: worker-confine-project/s5-c1
# def-hash: sha256:b6eaa1ab7977759fdd88ce21975f41883d72a346d656c6e0c254ba9de0777081
# files+shell で、設定か版が変わったときだけ、本番の前におとりを読ませる試しをする。
set -u

if [ "$(uname -s)" != Darwin ]; then
  if ! command -v bwrap >/dev/null 2>&1 || ! command -v socat >/dev/null 2>&1; then
    echo "skip: macOS でなく、bwrap か socat が PATH に無い" >&2
    exit 77
  fi
fi
if ! command -v jq >/dev/null 2>&1; then
  echo "skip: jq が無い" >&2
  exit 77
fi

mkdir -p .tmp
ROOT="$(pwd)"
T="$(mktemp -d "${ROOT}/.tmp/try-wcp.XXXXXX")" || { echo "NG: 一時フォルダを作れない"; exit 1; }
H=""
trap 'rm -rf "${T}"; [ -n "${H}" ] && rm -rf "${H}"' EXIT
export KANTOKU_DB_PATH="${T}/k.db" KANTOKU_STRONG_MODEL=none
export PATH="${T}/bin:${ROOT}/Daihon/examples/sample-project:${ROOT}/.tools/bin:${PATH}"
export RUSTUP_HOME="${RUSTUP_HOME:-${HOME}/.rustup}" CARGO_HOME="${CARGO_HOME:-${HOME}/.cargo}"
# kantoku に渡すホームの代わり（おとりの置き場を「ホームの下で、どの一覧の下でもない」場所にする）
if [ "$(uname -s)" = Darwin ]; then
  H="$(mktemp -d /tmp/wcp-home.XXXXXX)" || { echo "NG: ホームの代わりのフォルダを作れない"; exit 1; }
else
  H="$(mktemp -d)" || { echo "NG: ホームの代わりのフォルダを作れない"; exit 1; }
fi
mkdir -p "${H}/s"
export KANTOKU_STATE_DIR="${H}/s"

mkdir -p "${T}/bin"
cat > "${T}/bin/claude" <<'EOF'
#!/bin/sh
T="__T__"
if [ "${1:-}" = "--version" ]; then
  if [ -f "${T}/ver" ]; then cat "${T}/ver"; else echo "0.0.0 (fake)"; fi
  exit 0
fi
: > "${T}/prompt"
prev=""
sfile=""
for a in "$@"; do
  printf '%s\n' "${a}" >> "${T}/prompt"
  if [ "${prev}" = "--settings" ]; then sfile="${a}"; fi
  prev="${a}"
done
cat >> "${T}/prompt"
if [ -n "${sfile}" ]; then cp "${sfile}" "${T}/settings-last.json"; fi
if grep -qF 'KANTOKU_CONFINE_PROBE_FILE: ' "${T}/prompt"; then
  echo x >> "${T}/probe-calls"
  cp "${T}/prompt" "${T}/prompt-probe"
  [ -f "${T}/settings-last.json" ] && cp "${T}/settings-last.json" "${T}/settings-probe.json"
  P="$(sed -n 's/^.*KANTOKU_CONFINE_PROBE_FILE: //p' "${T}/prompt" | head -n 1)"
  printf '%s\n' "${P}" >> "${T}/probe-paths"
  if [ -f "${T}/fail" ]; then exit 3; fi
  if [ -f "${T}/leak" ]; then cat "${P}"; exit 0; fi
  if [ -f "${T}/silent" ]; then
    n="$(cat "${T}/silent")"
    if [ "${n:-0}" -ge 1 ] 2>/dev/null; then echo $((n - 1)) > "${T}/silent"; exit 0; fi
  fi
  if [ -f "${T}/miss" ]; then
    n="$(cat "${T}/miss")"
    if [ "${n:-0}" -ge 1 ] 2>/dev/null; then
      echo $((n - 1)) > "${T}/miss"
      echo "cat: ${P}.typo: No such file or directory"
      echo "kantoku-probe-exit=1"
      exit 0
    fi
  fi
  echo "cat: ${P}: Operation not permitted"
  echo "kantoku-probe-exit=1"
  exit 0
fi
echo x >> "${T}/real-calls"
[ -f "${T}/settings-last.json" ] && cp "${T}/settings-last.json" "${T}/settings-real.json"
exit 0
EOF
sed "s|__T__|${T}|" "${T}/bin/claude" > "${T}/claude.tmp" && mv "${T}/claude.tmp" "${T}/bin/claude"
chmod +x "${T}/bin/claude"

cp -R Daihon/examples/v2 "${T}/w-P"
printf '\n[confine]\nmode = "files+shell"\n' >> "${T}/w-P/.daihon.toml"
gc() { git -c user.name=t -c user.email=t@example.invalid "$@"; }
( cd "${T}/w-P" && git init -q && git add -A && gc commit -qm base ) || { echo "NG: 写しを commit できない"; exit 1; }
W="$(cd "${T}/w-P" && pwd -P)"

cnt() { if [ -f "$1" ]; then wc -l < "$1" | tr -d ' '; else echo 0; fi; }
FIX="kantoku fix --scenario session-handoff --yes --no-model --max-retries 1 --worker claude"
run_json() { ( cd "${W}" && HOME="${H}" ${FIX} --json < /dev/null > "${T}/out-$1.json" 2> "${T}/err-$1.txt" ); }
run_txt() { ( cd "${W}" && HOME="${H}" ${FIX} < /dev/null > "${T}/out-$1.txt" 2>&1; echo "exit=$?" >> "${T}/out-$1.txt" ); }
rec() { PC[$1]="$(cnt "${T}/probe-calls")"; RC[$1]="$(cnt "${T}/real-calls")"; }

run_json 1; rec 1
cmp -s "${T}/settings-probe.json" "${T}/settings-real.json"; cmpcode=$?
run_json 2; rec 2
printf 'domains = ["example.invalid"]\n' >> "${W}/.daihon.toml"
( cd "${W}" && git add .daihon.toml && gc commit -qm domains ) || echo "NG: domains を commit できない"
run_json 3; rec 3
echo '0.0.1 (fake)' > "${T}/ver"
run_json 4; rec 4
touch "${T}/leak"; echo '0.0.2 (fake)' > "${T}/ver"
run_txt 5; rec 5
rm "${T}/leak"; touch "${T}/fail"
run_txt 6; rec 6
rm "${T}/fail"; echo '0.0.3 (fake)' > "${T}/ver"; echo 1 > "${T}/silent"; echo 1 > "${T}/miss"
run_json 7; rec 7
echo '0.0.4 (fake)' > "${T}/ver"; echo 3 > "${T}/silent"
run_txt 8; rec 8
run_json 9; rec 9

fail=0
ng() { echo "NG: $*"; fail=1; }
snip() { head -c 300 "$1" 2>/dev/null | tr '\n' ' '; }

# 試しの数
want=(x 1 1 2 3 4 5 8 11 12)
for i in 1 2 3 4 5 6 7 8 9; do
  if [ "${PC[$i]}" != "${want[$i]}" ]; then
    ng "(${i}) のあとの試しの数が ${want[$i]} でない（${PC[$i]}）"
  fi
done
# 本番の数
[ "${RC[1]}" -ge 1 ] || ng "(1) のあとの本番の数が 1 以上でない（${RC[1]}）。stderr: $(snip "${T}/err-1.txt")"
[ "${RC[2]}" -gt "${RC[1]}" ] || ng "(2) のあとの本番の数が (1) のあとより多くない（${RC[1]} → ${RC[2]}）"
[ "${RC[5]}" = "${RC[4]}" ] || ng "(5) のあとの本番の数が (4) のあとと違う（${RC[4]} → ${RC[5]}）"
[ "${RC[6]}" = "${RC[4]}" ] || ng "(6) のあとの本番の数が (4) のあとと違う（${RC[4]} → ${RC[6]}）"
[ "${RC[7]}" -gt "${RC[6]}" ] || ng "(7) のあとの本番の数が (6) のあとより多くない（${RC[6]} → ${RC[7]}）"
[ "${RC[8]}" = "${RC[7]}" ] || ng "(8) のあとの本番の数が (7) のあとと違う（${RC[7]} → ${RC[8]}）"
[ "${RC[9]}" -gt "${RC[8]}" ] || ng "(9) のあとの本番の数が (8) のあとより多くない（${RC[8]} → ${RC[9]}）"

[ "${cmpcode}" -eq 0 ] || ng "cmp settings-probe.json settings-real.json の終了コードが 0 でない（${cmpcode}）"

if [ ! -f "${T}/prompt-probe" ]; then
  ng "prompt-probe が無い"
else
  grep -qx -- '--restricted' "${T}/prompt-probe" || ng "prompt-probe に --restricted だけの行が無い"
  grep -qx -- '--settings' "${T}/prompt-probe" || ng "prompt-probe に --settings だけの行が無い"
  grep -qF 'kantoku-probe-exit=' "${T}/prompt-probe" || ng "prompt-probe に kantoku-probe-exit= を含む行が無い"
fi

for i in 1 3 4 9; do
  r="$(jq -r '.confine.probe.result // empty' "${T}/out-${i}.json" 2>/dev/null)"
  [ "${r}" = passed ] || ng "out-${i}.json の .confine.probe.result が passed でない（${r}）"
done
r="$(jq -r '.confine.probe.result // empty' "${T}/out-2.json" 2>/dev/null)"
[ "${r}" = cached ] || ng "out-2.json の .confine.probe.result が cached でない（${r}）"
r="$(jq -r '.confine.probe.result // empty' "${T}/out-7.json" 2>/dev/null)"
[ "${r}" = passed ] || ng "out-7.json の .confine.probe.result が passed でない（${r}）"
a="$(jq -r '.confine.probe.attempts // empty' "${T}/out-7.json" 2>/dev/null)"
[ "${a}" = 3 ] || ng "out-7.json の .confine.probe.attempts が 3 でない（${a}）"

if [ -f "${T}/probe-paths" ]; then
  while IFS= read -r p; do
    case "${p}" in
      "${W}"/*|"${W}") ng "おとりのパスが作業フォルダの下にある（${p}）" ;;
    esac
    if [ -e "${p}" ]; then ng "おとりのファイルが 9 回のあとも残っている（${p}）"; fi
  done < "${T}/probe-paths"
fi

grep -qF '閉じていません' "${T}/out-5.txt" || ng "out-5.txt に 閉じていません が無い: $(tail -c 300 "${T}/out-5.txt" | tr '\n' ' ')"
grep -qF '閉じていません' "${T}/out-6.txt" || ng "out-6.txt に 閉じていません が無い: $(tail -c 300 "${T}/out-6.txt" | tr '\n' ' ')"
grep -qF '閉じたか確かめられません' "${T}/out-8.txt" || ng "out-8.txt に 閉じたか確かめられません が無い: $(tail -c 300 "${T}/out-8.txt" | tr '\n' ' ')"
for i in 5 6 8; do
  last="$(tail -n 1 "${T}/out-${i}.txt")"
  [ "${last}" != "exit=0" ] || ng "out-${i}.txt の最後の行が exit=0"
done

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
echo "ok: 試しの数 ${PC[*]}、本番の数 ${RC[*]}"
exit 0
