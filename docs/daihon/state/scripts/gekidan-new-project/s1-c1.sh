#!/usr/bin/env bash
# daihon-check: gekidan-new-project/s1-c1
# def-hash: sha256:92724dfa05cd29745b2e1b6c8fb7d57528b25bd7947e658f0cfabfae723096b7
# gekidan new で新しいプロジェクトを作ると、dev の 1 commit のリポジトリができ、台本の雛形とスキルが入り、入口に登録される。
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
for c in jq git cargo; do
  if ! command -v "${c}" >/dev/null 2>&1; then
    echo "${c} が見つからないので確かめられない"
    exit 77
  fi
done

ROOT="$(pwd)"
for t in kantoku sakka daihon; do
  if [ ! -x "${ROOT}/.tools/bin/${t}" ]; then
    echo "${ROOT}/.tools/bin/${t} が無いので確かめられない"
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
# mktemp の場所が symlink 越し（macOS の /var → /private/var）でも比べられるよう、実体の絶対パスも持つ
DR="$(cd "${D}" && pwd -P)"
export GEKIDAN_HOME="${D}/home" KANTOKU_STATE_DIR="${D}/ks" KANTOKU_DB_PATH="${D}/k.db" PATH="${ROOT}/.tools/bin:${PATH}" \
  GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.invalid GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.invalid

fail=0
ng() { echo "NG: $*"; fail=1; }

"${G}" new "${D}/herd-plugin" --name herd-plugin --title "群れのプラグイン" --json > "${D}/out.json" 2> "${D}/err.txt"
code=$?
echo "exit=${code}"
if [ "${code}" -ne 0 ]; then
  echo "NG: gekidan new の終了コードが 0 でない（exit=${code}）: $(head -c 300 "${D}/err.txt" | tr '\n' ' ')"
  exit 1
fi
if [ ! -d "${D}/herd-plugin" ]; then
  echo "NG: \$D/herd-plugin ができていない"
  exit 1
fi

# 絶対パスが $D/herd-plugin を指すか（見かけのパスか実体のパスのどちらかと同じ）
is_proj_path() {
  p="$1"
  case "${p}" in
    /*) ;;
    *) return 1 ;;
  esac
  [ "${p%/}" = "${D}/herd-plugin" ] && return 0
  [ "${p%/}" = "${DR}/herd-plugin" ] && return 0
  [ -d "${p}" ] && [ "$(cd "${p}" && pwd -P)" = "${DR}/herd-plugin" ] && return 0
  return 1
}

cd "${D}/herd-plugin" || { echo "NG: \$D/herd-plugin に入れない"; exit 1; }
branch="$(git branch --show-current 2>&1)"
count="$(git log --oneline 2>/dev/null | wc -l | tr -d ' ')"
porcelain="$(git status --porcelain 2>&1)"
remotes="$(git remote 2>&1)"
daihon validate > "${D}/validate.txt" 2>&1
v=$?
echo "v=${v}"
head_sha="$(git rev-parse HEAD 2>/dev/null)"
"${G}" project list --json > "${D}/list.json" 2> "${D}/list-err.txt"

# out.json
if ! jq -e . "${D}/out.json" >/dev/null 2>&1; then
  ng "out.json が JSON として読めない: $(head -c 200 "${D}/out.json" | tr '\n' ' ')"
else
  [ "$(jq -r '.ok' "${D}/out.json")" = "true" ] || ng "out.json の .ok が true でない（$(jq -c '.ok' "${D}/out.json")）"
  [ "$(jq -r '.name' "${D}/out.json")" = "herd-plugin" ] || ng "out.json の .name が herd-plugin でない（$(jq -c '.name' "${D}/out.json")）"
  out_path="$(jq -r '.path // empty' "${D}/out.json")"
  is_proj_path "${out_path}" || ng "out.json の .path が \$D/herd-plugin の絶対パスでない（${out_path}）"
  [ "$(jq -r '.registered' "${D}/out.json")" = "true" ] || ng "out.json の .registered が true でない（$(jq -c '.registered' "${D}/out.json")）"
  out_commit="$(jq -r '.commit // empty' "${D}/out.json")"
  if [ -z "${head_sha}" ] || [ "${out_commit}" != "${head_sha}" ]; then
    ng "out.json の .commit（${out_commit}）が git rev-parse HEAD（${head_sha}）と違う"
  fi
  jq -r '.next | if type == "array" then .[] else tostring end' "${D}/out.json" 2>/dev/null | grep -qF 'gekidan ask herd-plugin' \
    || ng "out.json の .next に gekidan ask herd-plugin が無い（$(jq -c '.next' "${D}/out.json")）"
fi

# リポジトリ
[ "${branch}" = "dev" ] || ng "ブランチが dev でない（${branch}）"
[ "${count}" = "1" ] || ng "commit が 1 つでない（${count} 個）"
[ -z "${porcelain}" ] || ng "git status --porcelain の出力が空でない: $(printf '%s' "${porcelain}" | head -n 5 | tr '\n' ' ')"
[ -z "${remotes}" ] || ng "git remote の出力が空でない（${remotes}）"
[ "${v}" -eq 0 ] || ng "daihon validate が 0 で終わらない（v=${v}）: $(tail -n 3 "${D}/validate.txt" | tr '\n' ' ')"

# 置かれたもの
[ -f .daihon.toml ] || ng ".daihon.toml が無い"
if [ -f daihon/spec.md ]; then
  grep -qF 'project: herd-plugin' daihon/spec.md || ng "daihon/spec.md に project: herd-plugin が無い"
  grep -qF 'title: 群れのプラグイン' daihon/spec.md || ng "daihon/spec.md に title: 群れのプラグイン が無い"
else
  ng "daihon/spec.md が無い"
fi
[ -f .claude/skills/sakka/SKILL.md ] || ng ".claude/skills/sakka/SKILL.md が無い"

# 登録
if ! jq -e . "${D}/list.json" >/dev/null 2>&1; then
  ng "project list --json の出力が JSON として読めない: $(head -c 200 "${D}/list.json" "${D}/list-err.txt" | tr '\n' ' ')"
else
  # herd-plugin を名前に持つ要素から、場所らしい文字列を全部拾う
  found_name=0
  found_path=0
  while IFS= read -r p; do
    found_name=1
    if [ -n "${p}" ] && is_proj_path "${p}"; then
      found_path=1
    fi
  done < <(jq -r '
    [.. | objects | select((.name? // .id? // "") == "herd-plugin")]
    | .[] | [.path?, .root?, .dir?, .location?] | map(select(type == "string")) | (if length == 0 then [""] else . end) | .[]
  ' "${D}/list.json")
  if [ "${found_name}" -eq 0 ]; then
    ng "list.json に herd-plugin が無い（$(head -c 300 "${D}/list.json" | tr '\n' ' ')）"
  elif [ "${found_path}" -eq 0 ]; then
    ng "list.json の herd-plugin の場所が \$D/herd-plugin の絶対パスでない（$(head -c 300 "${D}/list.json" | tr '\n' ' ')）"
  fi
fi

exit "${fail}"
