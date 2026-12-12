#!/usr/bin/env bash
# daihon-check: project-no-enqueue/s3-c1
# def-hash: sha256:6a258b61fae27a1dda6cd3d91a4c17a61fab4206caf74aee78edc432d6fc25b4
# gekidan project set の断り（登録していない名前・値の誤り・--enqueue なし・中から呼ばれた印）と、
# ほかのプロジェクトを登録しても enqueue の設定が消えないことを確かめる。
# gekidan は自分用の置き場（.tmp/gekidan-target）でビルドする。
set -u

# 中から呼ばれた印があれば、外さずに何も変えないまま終わる
if [ -n "${GEKIDAN_INSIDE_RUN:-}" ]; then
  echo "GEKIDAN_INSIDE_RUN が空でないので、この環境では確かめられない"
  exit 77
fi
for c in jq git cargo cmp; do
  if ! command -v "${c}" >/dev/null 2>&1; then
    echo "${c} が見つからないので確かめられない"
    exit 77
  fi
done

# ファイルの頭を 1 行に縮めて見せる（文字の途中で切れても止まらない）
snip() { cat "$@" 2>/dev/null | head -c 300 | LC_ALL=C tr '\n' ' '; }

ROOT="$(pwd)"
for t in kantoku sakka daihon; do
  if [ ! -x "${ROOT}/.tools/bin/${t}" ]; then
    echo "${ROOT}/.tools/bin/${t} が無いので確かめられない"
    exit 77
  fi
done

# 準備 G（置き場は自分用の .tmp/gekidan-target）
export CARGO_TARGET_DIR="${ROOT}/.tmp/gekidan-target"
build_log="$(scripts/build-gekidan.sh 2>&1)"
if [ $? -ne 0 ]; then
  printf '%s\n' "${build_log}" | tail -n 5
  echo "NG: scripts/build-gekidan.sh が失敗した"
  exit 1
fi
G="$(scripts/tools-dir.sh)/gekidan"
if [ ! -x "${G}" ]; then
  echo "NG: gekidan ができていない（${G}）"
  exit 1
fi
D="$(mktemp -d)"
trap 'rm -rf "${D}"' EXIT
export GEKIDAN_HOME="${D}/home" KANTOKU_STATE_DIR="${D}/ks" KANTOKU_DB_PATH="${D}/k.db" PATH="${ROOT}/.tools/bin:${PATH}"

cp -R Daihon/examples/v2 "${D}/app" && cd "${D}/app" && git init -q -b dev \
  && git config user.name t && git config user.email t@example.invalid \
  && printf '.daihon/\n.kantoku/\n' > .gitignore && git add -A && git commit -qm base
if [ $? -ne 0 ]; then
  echo "NG: 試験用のプロジェクト \$D/app の準備に失敗した"
  exit 1
fi
if ! "${G}" project add "${D}/app" --name app > "${D}/add.txt" 2>&1; then
  echo "NG: gekidan project add が失敗した: $(snip "${D}/add.txt")"
  exit 1
fi

if ! cp "${GEKIDAN_HOME}/projects.json" "${D}/p0.json"; then
  echo "NG: \$GEKIDAN_HOME/projects.json が無い"
  exit 1
fi

# (A)〜(D)
"${G}" project set nope --enqueue review > "${D}/a.txt" 2>&1; echo "exit=$?" > "${D}/a.exit"
"${G}" project set app --enqueue later > "${D}/b.txt" 2>&1; echo "exit=$?" > "${D}/b.exit"
"${G}" project set app > "${D}/c.txt" 2>&1; echo "exit=$?" > "${D}/c.exit"
GEKIDAN_INSIDE_RUN=kantoku-fix "${G}" project set app --enqueue review > "${D}/d.txt" 2>&1; echo "exit=$?" > "${D}/d.exit"

cp "${GEKIDAN_HOME}/projects.json" "${D}/p1.json" 2> "${D}/p1.err"

# (E)
DAIHON_AGENT=t "${G}" project set app --enqueue review > "${D}/e.txt" 2>&1; echo "exit=$?" > "${D}/e.exit"

mkdir "${D}/other" && "${G}" project add "${D}/other" --name other > "${D}/add2.txt" 2>&1
"${G}" project list --json > "${D}/list.json" 2> "${D}/list.err"

fail=0
ng() { echo "NG: $1"; fail=1; }

a_exit="$(head -n 1 "${D}/a.exit")"
b_exit="$(head -n 1 "${D}/b.exit")"
c_exit="$(head -n 1 "${D}/c.exit")"
d_exit="$(head -n 1 "${D}/d.exit")"
e_exit="$(head -n 1 "${D}/e.exit")"

# (A)
[ "${a_exit}" = "exit=2" ] || ng "(A) project set nope --enqueue review が exit=2 でない（${a_exit}）: $(snip "${D}/a.txt")"
grep -qF -- 'nope' "${D}/a.txt" || ng "(A) の出力に nope が無い: $(snip "${D}/a.txt")"

# (B)
[ "${b_exit}" = "exit=2" ] || ng "(B) project set app --enqueue later が exit=2 でない（${b_exit}）: $(snip "${D}/b.txt")"
for w in later now review default; do
  grep -qF -- "${w}" "${D}/b.txt" || ng "(B) の出力に ${w} が無い: $(snip "${D}/b.txt")"
done

# (C)
[ "${c_exit}" = "exit=2" ] || ng "(C) project set app が exit=2 でない（${c_exit}）: $(snip "${D}/c.txt")"

# (D)
if [ "${d_exit}" = "exit=0" ]; then
  ng "(D) GEKIDAN_INSIDE_RUN 付きの project set が終了コード 0 で終わった: $(snip "${D}/d.txt")"
fi
grep -qF -- 'GEKIDAN_INSIDE_RUN' "${D}/d.txt" || ng "(D) の出力に GEKIDAN_INSIDE_RUN が無い: $(snip "${D}/d.txt")"

# p1.json が p0.json と同じ
if [ ! -f "${D}/p1.json" ]; then
  ng "(A)〜(D) のあと projects.json が無い: $(snip "${D}/p1.err")"
elif ! cmp -s "${D}/p0.json" "${D}/p1.json"; then
  ng "(A)〜(D) のあと projects.json が変わった: 前 $(snip "${D}/p0.json") / 後 $(snip "${D}/p1.json")"
fi

# (E)
[ "${e_exit}" = "exit=0" ] || ng "(E) DAIHON_AGENT=t で project set app --enqueue review が exit=0 でない（${e_exit}）: $(snip "${D}/e.txt")"

# list.json
if ! jq -e . "${D}/list.json" >/dev/null 2>&1; then
  ng "list.json が JSON として読めない: $(snip "${D}/list.json" "${D}/list.err" "${D}/add2.txt")"
else
  jq -e 'any(.projects[]?; .name? == "app" and .enqueue? == "review")' "${D}/list.json" >/dev/null 2>&1 \
    || ng "list.json の app の要素の .enqueue が review でない: $(jq -c '[.projects[]? | select(.name? == "app")]' "${D}/list.json" 2>/dev/null | head -c 300)"
  jq -e 'any(.projects[]?; .name? == "other" and has("enqueue") and .enqueue == null)' "${D}/list.json" >/dev/null 2>&1 \
    || ng "list.json の other の要素の .enqueue が null でない: $(jq -c '[.projects[]? | select(.name? == "other")]' "${D}/list.json" 2>/dev/null | head -c 300) $(snip "${D}/add2.txt")"
fi

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
echo "OK: (A)〜(C) は exit=2、(D) は断られ、projects.json は変わらず、(E) の review はほかの登録のあとも残った"
exit 0
