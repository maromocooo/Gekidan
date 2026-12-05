#!/usr/bin/env bash
# daihon-check: quick-start/s2-c4
# def-hash: sha256:c6adc94c2739f58333a6ee68f435c13aa14edaad886238d8f8c4ca808c7b7799
# s2-c1 の手順（作業中の中身を写し、写しで git init・commit し、PATH から道具を外して
# README の Quick start のコマンドを git clone と cd を除いて打つ）を毎回新しい写しでやり直してから、
# 続けて写しの一番上で、PATH から .tools/bin を外し、CARGO_TARGET_DIR を同じ絶対パスにしたまま
# scripts/watch-example.sh をもう一度打つ（ビルドは打たない）。終了コードが 1 で、
# 最後の案内（「==> 見張りが止まったチェック:」の行から最後まで）より前に「次に打つコマンド:」の行があり、
# 最後の案内の中に「自分のプロジェクトで使い始める」と「見本」をどちらも含む 1 行があることを確かめる。
# ビルドの置き場 .tmp/qs-mac/cargo-target は s2-c1 と同じものを使い、消さずに残す（ビルドの貯め置き）。
set -u

root="$(pwd)"
ct="${root}/.tmp/qs-mac/cargo-target"

[ -f README.md ] || { echo "NG: README.md が無い"; exit 1; }
command -v git >/dev/null 2>&1 || { echo "SKIP: git が無い"; exit 77; }
command -v tar >/dev/null 2>&1 || { echo "SKIP: tar が無い"; exit 77; }

d="$(mktemp -d)"
mkdir -p "${root}/.tmp/qs-mac"
w="$(mktemp -d "${root}/.tmp/qs-mac/s2-c4.XXXXXX")"
copy="${w}/gk"
cleanup() { rm -rf "${w}" "${d}"; }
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
[ -s "${d}/section" ] || { echo "NG: README.md に Quick start の節が無い"; exit 1; }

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
[ "${n_cmds}" -gt 0 ] || { echo "NG: Quick start に git clone と cd 以外のコマンドが無い"; exit 1; }

# ---- 2. 作業中の中身を更新日時を保って写す（git で無視しているものと .tmp/ を除く。サブモジュールの中も同じ） ----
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
      (cd "${root}" && find "${pre}${p}" \( -type f -o -type l \) ! -path '*/target/*' ! -path '*/.git/*')
    fi
  done < "${subs}"
}

mkdir -p "${copy}"
list_files "" > "${d}/files"
n_files="$(grep -c . "${d}/files" || true)"
[ "${n_files}" -gt 0 ] || { echo "NG: 写すファイルが無い"; exit 1; }
tr '\n' '\0' < "${d}/files" > "${d}/files0"
if ! (cd "${root}" && tar -cf - --null -T "${d}/files0") | (cd "${copy}" && tar -xpf -); then
  echo "NG: 写しに失敗した"
  exit 1
fi
echo "写した: ${n_files} ファイル"

export GIT_AUTHOR_NAME="${GIT_AUTHOR_NAME:-qs-check}" GIT_AUTHOR_EMAIL="${GIT_AUTHOR_EMAIL:-qs-check@example.invalid}"
export GIT_COMMITTER_NAME="${GIT_COMMITTER_NAME:-qs-check}" GIT_COMMITTER_EMAIL="${GIT_COMMITTER_EMAIL:-qs-check@example.invalid}"
if ! (cd "${copy}" && git init -q && git add -A && git -c commit.gpgsign=false commit -qm base); then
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
if [ -n "$(PATH="${newpath}" command -v kantoku 2>/dev/null)" ]; then
  echo "NG: PATH から kantoku を外せなかった"
  exit 1
fi
PATH="${newpath}" command -v cargo >/dev/null 2>&1 || { echo "SKIP: cargo が無い（Rust が入っていない）"; exit 77; }
mkdir -p "${ct}"

unset_marks() {
  for v in $(env | sed -n 's/^\(KANTOKU_[A-Za-z0-9_]*\)=.*/\1/p; s/^\(DAIHON_[A-Za-z0-9_]*\)=.*/\1/p'); do
    unset "${v}"
  done
}

# ---- 4. s2-c1: コマンドを写しの一番上で上から順に打つ ----
(
  export PATH="${newpath}"
  export CARGO_TARGET_DIR="${ct}"
  unset_marks
  cd "${copy}" && bash "${d}/cmds"
) < /dev/null > "${d}/out1" 2>&1
for b in daihon kantoku sakka; do
  [ -x "${ct}/release/${b}" ] || { echo "NG: ${ct#"${root}/"}/release/${b} が無い（ビルドが通らなかった）"; tail -n 20 "${d}/out1"; exit 1; }
done

# ---- 5. s2-c4: 続けて scripts/watch-example.sh をもう一度打つ（ビルドは打たない） ----
(
  export PATH="${newpath}"
  export CARGO_TARGET_DIR="${ct}"
  unset_marks
  cd "${copy}" && scripts/watch-example.sh
) < /dev/null > "${d}/out" 2>&1
rc=$?
echo "scripts/watch-example.sh の終了コード: ${rc}"

# 最後の案内は、最後に出た「==> 見張りが止まったチェック:」の行から最後まで
start="$(grep -n '^==> 見張りが止まったチェック:' "${d}/out" | tail -n 1 | cut -d: -f1)"
if [ -n "${start}" ]; then
  head -n "$((start - 1))" "${d}/out" > "${d}/head"
  tail -n "+${start}" "${d}/out" > "${d}/tail"
else
  : > "${d}/head"; : > "${d}/tail"
fi
echo "---- 最後の案内 ----"
cat "${d}/tail"
echo "----"

fail=0
ng() { echo "NG: $*"; fail=1; }

if [ "${rc}" -eq 1 ]; then
  echo "OK: 終了コードは 1"
else
  ng "終了コードが 1 でない（${rc}）"
fi

if [ ! -s "${d}/tail" ]; then
  ng "出力に「==> 見張りが止まったチェック:」の行が無い"
  echo "---- 出力の最後の 15 行 ----"; tail -n 15 "${d}/out"
else
  if grep -qF '次に打つコマンド:' "${d}/head"; then
    echo "OK: 最後の案内より前に「次に打つコマンド:」の行がある"
    grep -F '次に打つコマンド:' "${d}/head" | head -n 3
  else
    ng "最後の案内より前に「次に打つコマンド:」の行が無い"
  fi
  if grep -F '自分のプロジェクトで使い始める' "${d}/tail" | grep -qF '見本'; then
    echo "OK: 最後の案内に「自分のプロジェクトで使い始める」と「見本」をどちらも含む行がある"
  else
    ng "最後の案内に「自分のプロジェクトで使い始める」と「見本」をどちらも含む行が無い"
  fi
fi

exit "${fail}"
