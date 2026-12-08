#!/usr/bin/env bash
# daihon-check: new-approve-commit/s1-c1
# def-hash: sha256:3668a9c1209697faa4d064d9e36fc8d0ef1c3531678d550b276d98471e3fac64
# gekidan new で作ったプロジェクトの最初の commit の .daihon.toml に [commit] の approvals = true が入り、
# 作業中のフォルダがきれいで、daihon validate が通る。
set -u

# 目印の無いシェルが要る。目印があれば外さずに終わる
if [ -n "${DAIHON_AGENT:-}" ]; then
  echo "DAIHON_AGENT が空でないので、目印の無いシェルが要るこのチェックは確かめられない"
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

# 準備 N（gekidan-new-project と同じ）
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
if [ ! -d "${D}/app" ]; then
  echo "NG: gekidan new のあと \$D/app ができていない"
  exit 1
fi

cd "${D}/app" || { echo "NG: \$D/app に入れない"; exit 1; }

# 1) git show HEAD:.daihon.toml に [commit] の行があり、その表の中に approvals = true の行がある
if ! git show HEAD:.daihon.toml > "${D}/toml.txt" 2> "${D}/show-err.txt"; then
  ng "git show HEAD:.daihon.toml が失敗した: $(head -c 200 "${D}/show-err.txt" | tr '\n' ' ')"
else
  has_table="$(awk '/^[ \t]*\[[ \t]*commit[ \t]*\][ \t]*(#.*)?$/ { print "yes"; exit }' "${D}/toml.txt")"
  has_key="$(awk '
    /^[ \t]*\[/ { in_t = ($0 ~ /^[ \t]*\[[ \t]*commit[ \t]*\][ \t]*(#.*)?$/) ? 1 : 0; next }
    in_t && /^[ \t]*approvals[ \t]*=[ \t]*true[ \t]*(#.*)?$/ { print "yes"; exit }
  ' "${D}/toml.txt")"
  if [ "${has_table}" != "yes" ]; then
    ng "HEAD の .daihon.toml に [commit] の行が無い"
  elif [ "${has_key}" != "yes" ]; then
    ng "HEAD の .daihon.toml の [commit] の表の中に approvals = true の行が無い"
  fi
  # TOML として読めるときは commit.approvals が真かも見る（tomllib が無ければ上の行の検査だけ）
  if command -v python3 >/dev/null 2>&1 && python3 -I -c 'import tomllib' >/dev/null 2>&1; then
    tv="$(python3 -I -c '
import sys, tomllib
with open(sys.argv[1], "rb") as f:
    d = tomllib.load(f)
c = d.get("commit")
print("true" if isinstance(c, dict) and c.get("approvals") is True else "false")
' "${D}/toml.txt" 2>&1)"
    if [ "${tv}" != "true" ]; then
      ng "HEAD の .daihon.toml を TOML として読むと commit.approvals が真でない（${tv}）"
    fi
  fi
fi

# 2) git status --porcelain の出力が空
st="$(git status --porcelain 2>&1)"
if [ -n "${st}" ]; then
  ng "git status --porcelain の出力が空でない: $(printf '%s' "${st}" | head -n 5 | tr '\n' ' ')"
fi

# 3) daihon validate; v=0
daihon validate > "${D}/validate.txt" 2>&1
v=$?
echo "v=${v}"
if [ "${v}" -ne 0 ]; then
  ng "daihon validate の終了コードが 0 でない（v=${v}）: $(tail -n 3 "${D}/validate.txt" | tr '\n' ' ')"
fi

cd "${ROOT}" || true
exit "${fail}"
