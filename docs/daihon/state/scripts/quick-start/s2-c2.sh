#!/usr/bin/env bash
# daihon-check: quick-start/s2-c2
# def-hash: sha256:45c193b0fad8b52b90fdd37e760ad9a0d9cd3959c9579de7fc782fafe91aba6a
# s2-c1 の手順（作業中の中身を写し、写しで git init・commit し、PATH から道具を外して
# README の Quick start のコマンドを git clone と cd を除いて打つ）を毎回新しい写しでやり直し、
# 続けて写しの中で git status --porcelain が何も出さないことと、README に書かれた作業用のフォルダの
# 見本の写しで session-start の s1-c1 の result.by が script であることを確かめる。
# ビルドの置き場 .tmp/qs-mac/cargo-target は s2-c1 と同じものを使い、消さずに残す（ビルドの貯め置き）。
set -u

root="$(pwd)"
ct="${root}/.tmp/qs-mac/cargo-target"
orig_path="${PATH}"

[ -f README.md ] || { echo "NG: README.md が無い"; exit 1; }
command -v git >/dev/null 2>&1 || { echo "SKIP: git が無い"; exit 77; }
command -v tar >/dev/null 2>&1 || { echo "SKIP: tar が無い"; exit 77; }
command -v jq >/dev/null 2>&1 || { echo "SKIP: jq が無い"; exit 77; }

d="$(mktemp -d)"
mkdir -p "${root}/.tmp/qs-mac"
w="$(mktemp -d "${root}/.tmp/qs-mac/s2-c2.XXXXXX")"
copy="${w}/gk"
cleanup() { rm -rf "${w}" "${d}"; }
trap cleanup EXIT

# ---- 1. README の Quick start の節とコマンドを取り出す ----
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

# README に書かれた作業用のフォルダ（コードブロックの外で「見本の写し」と書かれた行の、かっこで囲んだパス）
work_rel="$(awk '
  /^[ \t]*(```|~~~)/ { fence = !fence; next }
  !fence && index($0, "見本の写し") > 0 {
    s = $0
    while (match(s, /`[^`]+`/)) {
      tok = substr(s, RSTART + 1, RLENGTH - 2)
      s = substr(s, RSTART + RLENGTH)
      if (tok ~ /^[A-Za-z0-9._-]+(\/[A-Za-z0-9._-]+)*\/?$/ && tok ~ /\//) { print tok; exit }
    }
  }
' "${d}/section")"
work_rel="${work_rel%/}"
[ -n "${work_rel}" ] || { echo "NG: README の Quick start に作業用のフォルダ（見本の写しの場所）が書かれていない"; exit 1; }
echo "README に書かれた作業用のフォルダ: ${work_rel}"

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

# ---- 4. コマンドを写しの一番上で上から順に打つ ----
(
  export PATH="${newpath}"
  export CARGO_TARGET_DIR="${ct}"
  for v in $(env | sed -n 's/^\(KANTOKU_[A-Za-z0-9_]*\)=.*/\1/p; s/^\(DAIHON_[A-Za-z0-9_]*\)=.*/\1/p'); do
    unset "${v}"
  done
  cd "${copy}" && bash "${d}/cmds"
) < /dev/null > "${d}/out" 2>&1
echo "---- Quick start の出力の最後の 5 行 ----"
tail -n 5 "${d}/out"
echo "----"

fail=0
ng() { echo "NG: $*"; fail=1; }

# ---- 5. 続けて写しの中で git status --porcelain ----
if ! (cd "${copy}" && git status --porcelain) > "${d}/status" 2> "${d}/status.err"; then
  ng "写しの中で git status --porcelain が失敗した: $(head -n 3 "${d}/status.err")"
elif [ -s "${d}/status" ]; then
  ng "git status --porcelain が何か出した（追跡しているファイルが変わったか、無視されていないファイルができた）:"
  head -n 20 "${d}/status" | sed 's/^/    /'
else
  echo "OK: git status --porcelain は何も出さない"
fi

# ---- 6. README に書かれた作業用のフォルダの見本の写しで jq ----
wdir="${copy}/${work_rel}"
if [ ! -d "${wdir}" ]; then
  ng "作業用のフォルダ ${work_rel} が写しの中に無い"
else
  by="$(cd "${wdir}" && PATH="${orig_path}" jq -r '.checks["s1-c1"].result.by' daihon/state/scenarios/session-start.json 2> "${d}/jq.err")"
  rc=$?
  if [ "${rc}" -ne 0 ]; then
    ng "jq が終了コード ${rc} で終わった: $(head -n 3 "${d}/jq.err")"
  elif [ "${by}" = "script" ]; then
    echo "OK: jq は script を出した"
  else
    ng "jq の出力が script でない: ${by}"
  fi
fi

exit "${fail}"
