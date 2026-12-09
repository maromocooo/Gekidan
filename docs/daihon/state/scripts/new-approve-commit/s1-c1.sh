#!/usr/bin/env bash
# daihon-check: new-approve-commit/s1-c1
# def-hash: sha256:f7a5fa1430b255d9c9cd8eb18daf5f64867db2081eeb28a79ef0cd374bf973c7
# gekidan new で作ったプロジェクトの最初の commit の .daihon.toml に [commit] の approvals = true が入り、作業中のフォルダがきれいで、daihon validate が通る。
set -u

# 目印の無いシェルが要る。目印があれば外さずに終わる
if [ -n "${DAIHON_AGENT:-}" ]; then
  echo "DAIHON_AGENT が空でないので、目印の無いシェルが要るこのチェックは確かめられない"
  exit 77
fi
# 中から呼ばれた印があると gekidan new は断るので、印も外さずに終わる
if [ -n "${GEKIDAN_INSIDE_RUN:-}" ]; then
  echo "GEKIDAN_INSIDE_RUN が空でないので、印の無いシェルが要るこのチェックは確かめられない"
  exit 77
fi
for c in git cargo awk; do
  if ! command -v "${c}" >/dev/null 2>&1; then
    echo "${c} が見つからないので確かめられない"
    exit 77
  fi
done

ROOT="$(pwd)"
for t in kantoku sakka daihon; do
  if [ ! -x "${ROOT}/.tools/bin/${t}" ]; then
    echo ".tools/bin/${t} が無いので確かめられない"
    exit 77
  fi
done

# 準備 N（gekidan のビルドの置き場は、リポジトリのルートの .tmp/gekidan-target）
export CARGO_TARGET_DIR="${ROOT}/.tmp/gekidan-target"
build_log="$(scripts/build-gekidan.sh 2>&1)"
if [ $? -ne 0 ]; then
  printf '%s\n' "${build_log}" | tail -n 5
  echo "NG: scripts/build-gekidan.sh が失敗した"
  exit 1
fi
G="$(scripts/tools-dir.sh)/gekidan"
D="$(mktemp -d)"
trap 'rm -rf "${D}"' EXIT
export GEKIDAN_HOME="${D}/home" KANTOKU_STATE_DIR="${D}/ks" KANTOKU_DB_PATH="${D}/k.db" PATH="${ROOT}/.tools/bin:${PATH}" \
  GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.invalid GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.invalid

fail=0
ng() { echo "NG: $*"; fail=1; }

"${G}" new "${D}/app" --name app > "${D}/out.txt" 2> "${D}/err.txt"
code=$?
echo "exit=${code}"
if [ "${code}" -ne 0 ]; then
  echo "NG: gekidan new の終了コードが 0 でない（exit=${code}）: $(head -c 300 "${D}/err.txt" | tr '\n' ' ')"
  exit 1
fi

cd "${D}/app" || { echo "NG: \$D/app に入れない"; exit 1; }

toml="$(git show HEAD:.daihon.toml 2>&1)"
toml_code=$?
porcelain="$(git status --porcelain 2>&1)"
daihon validate > "${D}/validate.txt" 2>&1
v=$?
echo "v=${v}"

# .daihon.toml（最初の commit の中身）
if [ "${toml_code}" -ne 0 ]; then
  ng "git show HEAD:.daihon.toml が失敗した: $(printf '%s' "${toml}" | head -c 200 | tr '\n' ' ')"
else
  # [commit] の表を探し、その表の中（次の表の見出しまで）に approvals = true があるかを見る
  r="$(printf '%s\n' "${toml}" | awk '
    BEGIN { in_t = 0; has_t = 0; has_a = 0 }
    {
      line = $0
      sub(/\r$/, "", line)
      if (line ~ /^[ \t]*\[/) {
        in_t = (line ~ /^[ \t]*\[[ \t]*commit[ \t]*\][ \t]*(#.*)?$/) ? 1 : 0
        if (in_t) has_t = 1
        next
      }
      if (in_t && line ~ /^[ \t]*approvals[ \t]*=[ \t]*true[ \t]*(#.*)?$/) has_a = 1
    }
    END { print has_t " " has_a }
  ')"
  case "${r}" in
    "1 1") ;;
    "1 0") ng "git show HEAD:.daihon.toml の [commit] の表に approvals = true の行が無い: $(printf '%s' "${toml}" | tr '\n' ' ' | head -c 300)" ;;
    *) ng "git show HEAD:.daihon.toml に [commit] の行が無い: $(printf '%s' "${toml}" | tr '\n' ' ' | head -c 300)" ;;
  esac
fi

[ -z "${porcelain}" ] || ng "git status --porcelain の出力が空でない: $(printf '%s' "${porcelain}" | head -n 5 | tr '\n' ' ')"
[ "${v}" -eq 0 ] || ng "daihon validate が 0 で終わらない（v=${v}）: $(tail -n 3 "${D}/validate.txt" | tr '\n' ' ')"

exit "${fail}"
