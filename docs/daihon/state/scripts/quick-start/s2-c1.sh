#!/usr/bin/env bash
# daihon-check: quick-start/s2-c1
# def-hash: sha256:78d0a6c197b030da99b6899eaef671bf655c585e7f7dbba5a5747c1d23257074
# 作業中の中身を .tmp/qs-mac/elsewhere/gk に写し、PATH から道具を外して
# README の Quick start のコマンド（git clone と cd の行を除く）を写しの一番上で打つ。
# ビルドの置き場 .tmp/qs-mac/cargo-target は、定義どおり消さずに残す（2 回目からは差分だけのビルドになる）。
set -u

root="$(pwd)"
copy_rel=".tmp/qs-mac/elsewhere/gk"
copy="${root}/${copy_rel}"
ct="${root}/.tmp/qs-mac/cargo-target"

[ -f README.md ] || { echo "NG: README.md が無い"; exit 1; }
command -v git >/dev/null 2>&1 || { echo "SKIP: git が無い"; exit 77; }
command -v tar >/dev/null 2>&1 || { echo "SKIP: tar が無い"; exit 77; }

d="$(mktemp -d)"
cleanup() { rm -rf "${copy}"; rmdir "${root}/.tmp/qs-mac/elsewhere" 2>/dev/null; rm -rf "${d}"; }
trap cleanup EXIT

# ---- 1. README の Quick start のコマンドを取り出す ----
awk '
  BEGIN { insec = 0; fence = 0; lvl = 0 }
  {
    line = $0
    if (!fence && match(line, /^#+[ \t]/)) {
      l = RLENGTH - 1
      title = substr(line, RLENGTH + 1)
      if (insec && l <= lvl) { insec = 0 }
      if (!insec && tolower(title) ~ /^quick[ -]?start/) { insec = 1; lvl = l; next }
    }
    if (line ~ /^[ \t]*(```|~~~)/) { fence = !fence }
    if (insec) print line
  }
' README.md > "${d}/section"
if [ ! -s "${d}/section" ]; then
  echo "NG: README.md に Quick start の節が無い（打つコマンドが無い）"
  exit 1
fi

# 最初のコードブロックの中身（行末の \ による継続は 1 行につなぐ）
awk '
  BEGIN { fence = 0; nblk = 0; buf = "" }
  /^[ \t]*(```|~~~)/ { if (!fence) { fence = 1; nblk++ } else { fence = 0 }; next }
  fence && nblk == 1 {
    line = $0
    if (line ~ /\\[ \t]*$/) { sub(/\\[ \t]*$/, "", line); buf = buf line " "; next }
    print buf line; buf = ""
  }
' "${d}/section" > "${d}/code"

: > "${d}/cmds"
while IFS= read -r line; do
  t="$(printf '%s' "${line}" | sed -e 's/^[[:space:]]*//')"
  case "${t}" in
    '' ) continue ;;
    '#'* ) continue ;;
    'git clone'* ) continue ;;
    'cd' | 'cd '* ) continue ;;
  esac
  printf '%s\n' "${line}" >> "${d}/cmds"
done < "${d}/code"
n_cmds="$(grep -c . "${d}/cmds" || true)"
if [ "${n_cmds}" -eq 0 ]; then
  echo "NG: Quick start に git clone と cd 以外のコマンドが無い"
  exit 1
fi
echo "打つコマンド（${n_cmds} 行）:"
sed 's/^/  /' "${d}/cmds"

# ---- 2. 前の写しを消し、作業中の中身を更新日時を保って写す ----
list_files() { # $1 = リポジトリのフォルダ（root からの相対。root 自身は空）
  local rel="$1" dir pre subs p
  if [ -z "${rel}" ]; then dir="${root}"; pre=""; else dir="${root}/${rel}"; pre="${rel}/"; fi
  subs="${d}/subs.$(printf '%s' "${rel}" | tr '/' '_')"
  git -C "${dir}" ls-files -s 2>/dev/null | awk '$1 == "160000" { sub(/^[^\t]*\t/, ""); print }' > "${subs}" || true
  git -C "${dir}" ls-files -co --exclude-standard 2>/dev/null | while IFS= read -r p; do
    grep -qxF -- "${p}" "${subs}" && continue
    case "${pre}${p}" in .tmp | .tmp/*) continue ;; esac
    if [ -e "${dir}/${p}" ] || [ -L "${dir}/${p}" ]; then
      [ -d "${dir}/${p}" ] && [ ! -L "${dir}/${p}" ] && continue
      printf '%s\n' "${pre}${p}"
    fi
  done
  while IFS= read -r p; do
    [ -n "${p}" ] || continue
    if [ -e "${dir}/${p}/.git" ]; then
      list_files "${pre}${p}"
    elif [ -d "${dir}/${p}" ]; then
      # git でないサブモジュールのフォルダ（中身をそのまま写す）
      (cd "${root}" && find "${pre}${p}" \( -type f -o -type l \) ! -path '*/target/*' ! -path '*/.git/*')
    fi
  done < "${subs}"
}

rm -rf "${copy}"
mkdir -p "${copy}"
list_files "" > "${d}/files"
n_files="$(grep -c . "${d}/files" || true)"
[ "${n_files}" -gt 0 ] || { echo "NG: 写すファイルが無い"; exit 1; }
tr '\n' '\0' < "${d}/files" > "${d}/files0"
if ! (cd "${root}" && tar -cf - --null -T "${d}/files0") | (cd "${copy}" && tar -xpf -); then
  echo "NG: 写しに失敗した"
  exit 1
fi
echo "写した: ${n_files} ファイル → ${copy_rel}"

export GIT_AUTHOR_NAME="${GIT_AUTHOR_NAME:-qs-check}" GIT_AUTHOR_EMAIL="${GIT_AUTHOR_EMAIL:-qs-check@example.invalid}"
export GIT_COMMITTER_NAME="${GIT_COMMITTER_NAME:-qs-check}" GIT_COMMITTER_EMAIL="${GIT_COMMITTER_EMAIL:-qs-check@example.invalid}"
if ! (cd "${copy}" && git init -q && git add -A && git commit -qm base); then
  echo "NG: 写しの中で git init / add / commit に失敗した"
  exit 1
fi

# ---- 3. PATH から .tools/bin を外し、CARGO_TARGET_DIR を決める ----
newpath=""
oldifs="${IFS}"; IFS=':'
for p in ${PATH}; do
  case "${p}" in
    '' | */.tools/bin | */.tools/bin/ ) continue ;;
  esac
  if [ -x "${p}/kantoku" ] || [ -x "${p}/daihon" ] || [ -x "${p}/sakka" ]; then continue; fi
  newpath="${newpath:+${newpath}:}${p}"
done
IFS="${oldifs}"
if ! PATH="${newpath}" command -v cargo >/dev/null 2>&1 && [ -x "${HOME}/.cargo/bin/cargo" ] \
   && [ ! -e "${HOME}/.cargo/bin/kantoku" ]; then
  newpath="${newpath}:${HOME}/.cargo/bin"
fi
export PATH="${newpath}"
if [ -n "$(command -v kantoku 2>/dev/null)" ]; then
  echo "NG: PATH から kantoku を外せなかった"
  exit 1
fi
command -v cargo >/dev/null 2>&1 || { echo "SKIP: cargo が無い（Rust が入っていない）"; exit 77; }
mkdir -p "${ct}"
export CARGO_TARGET_DIR="${ct}"
# 初めての人の手元にあたるよう、Kantoku・Daihon の中から渡される変数は外す
for v in $(env | sed -n 's/^\(KANTOKU_[A-Za-z0-9_]*\)=.*/\1/p; s/^\(DAIHON_[A-Za-z0-9_]*\)=.*/\1/p'); do
  unset "${v}"
done

# ---- 4. コマンドを写しの一番上で上から順に打つ ----
{
  i=0
  while IFS= read -r line; do
    i=$((i + 1))
    printf '%s\n' "${line}"
    printf 'echo "$?" > "%s/rc.%s"\n' "${d}" "${i}"
  done < "${d}/cmds"
} > "${d}/run.sh"
(cd "${copy}" && bash "${d}/run.sh") < /dev/null > "${d}/out" 2>&1
echo "---- 出力の最後の 20 行 ----"
tail -n 20 "${d}/out"
echo "----"

fail=0
ng() { echo "NG: $*"; fail=1; }

# ビルドが最後まで走った（最後の行より前のコマンドが全部 0 で終わった。最後の行は見張りなので終了コードは問わない）
i=0
while [ "${i}" -lt "${n_cmds}" ]; do
  i=$((i + 1))
  if [ ! -f "${d}/rc.${i}" ]; then
    ng "${i} 行目のコマンドが最後まで走らなかった"
  elif [ "${i}" -lt "${n_cmds}" ] && [ "$(cat "${d}/rc.${i}")" != "0" ]; then
    ng "${i} 行目のコマンドが終了コード $(cat "${d}/rc.${i}") で終わった"
  fi
done

for b in daihon kantoku sakka; do
  if [ -x "${ct}/release/${b}" ]; then echo "OK: cargo-target/release/${b} がある"; else ng "cargo-target/release/${b} が無い"; fi
done

tdirs="$(cd "${copy}" && find . -name target -type d -print 2>/dev/null | head -n 5)"
if [ -n "${tdirs}" ]; then ng "写しの中に target フォルダができた: ${tdirs}"; else echo "OK: 写しの中に target フォルダは無い"; fi

has_line() { # $1 シナリオ $2 チェック $3 結果の正規表現
  grep -F -- "$1" "${d}/out" | grep -E -- "(^|[^A-Za-z0-9-])$2([^A-Za-z0-9-]|$)" | grep -Eq -- "$3"
}
has_line session-start s1-c1 '通った|passed' && echo "OK: session-start s1-c1 が通った" || ng "session-start の s1-c1 が通ったことが出ていない"
has_line session-start s1-c2 '通った|passed' && echo "OK: session-start s1-c2 が通った" || ng "session-start の s1-c2 が通ったことが出ていない"
has_line session-handoff s1-c2 '落ちた|failed' && echo "OK: session-handoff s1-c2 が落ちた" || ng "session-handoff の s1-c2 が落ちたことが出ていない"

tail -n 10 "${d}/out" > "${d}/last"
if grep -F 'session-handoff' "${d}/last" | grep -q 's1-c2' || { grep -q 'session-handoff' "${d}/last" && grep -q 's1-c2' "${d}/last"; }; then
  echo "OK: 最後の数行に止まったチェック（session-handoff s1-c2）が出ている"
else
  ng "最後の数行に止まったチェック（session-handoff の s1-c2）が出ていない"
fi
if grep -q '試験台' "${d}/last" && grep -q 'わざと' "${d}/last"; then
  echo "OK: 最後の数行に、見本の試験台でわざと作っていない所だと出ている"
else
  ng "最後の数行に、見本の試験台でわざと作っていない所だという説明が無い"
fi

exit "${fail}"
