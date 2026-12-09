#!/usr/bin/env bash
# daihon-check: new-spike-commit/s1-c1
# def-hash: sha256:55628c37f104aab73f98bc0fe2b6baef5aa56723f8c09c4a658473625a78e3f2
# gekidan new で作ったプロジェクトの最初の commit の .daihon.toml で commit.approvals と commit.spikes が真、
# 作業中のフォルダがきれいで、daihon validate が通る。
set -u

# 目印の無いシェルが要る。目印があれば外さずに終わる
if [ -n "${DAIHON_AGENT:-}" ]; then
  echo "DAIHON_AGENT が空でないので、目印の無いシェルが要るこのチェックは確かめられない"
  exit 77
fi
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

# 準備 N（gekidan-new-project と同じ。gekidan のビルドの置き場は、リポジトリのルートの .tmp/gekidan-target）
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
if [ ! -d "${D}/app" ]; then
  echo "NG: gekidan new のあと \$D/app ができていない"
  exit 1
fi

cd "${D}/app" || { echo "NG: \$D/app に入れない"; exit 1; }

# TOML の commit.<key> が真かを返す（true / false）。
# python3 の tomllib があればそれで読み、無ければ [commit] の表・ルートの commit.<key>・インラインの commit = { ... } を awk で読む。
toml_commit_true() {
  file="$1"; key="$2"
  if command -v python3 >/dev/null 2>&1 && python3 -I -c 'import tomllib' >/dev/null 2>&1; then
    python3 -I -c '
import sys, tomllib
with open(sys.argv[1], "rb") as f:
    d = tomllib.load(f)
c = d.get("commit")
print("true" if isinstance(c, dict) and c.get(sys.argv[2]) is True else "false")
' "${file}" "${key}" 2>/dev/null || echo "false"
    return
  fi
  awk -v k="${key}" '
    function strip(s) { sub(/[ \t]+#.*$/, "", s); sub(/^[ \t]+/, "", s); sub(/[ \t]+$/, "", s); return s }
    BEGIN { tbl = ""; val = "" }
    {
      line = $0
      if (line ~ /^[ \t]*#/ || line ~ /^[ \t]*$/) next
      if (line ~ /^[ \t]*\[\[/) { tbl = "#array"; next }
      if (line ~ /^[ \t]*\[/) {
        h = line; sub(/^[ \t]*\[[ \t]*/, "", h); sub(/[ \t]*\].*$/, "", h); gsub(/"/, "", h); gsub(/[ \t]/, "", h)
        tbl = h; next
      }
      l = strip(line)
      eq = index(l, "=")
      if (eq == 0) next
      lhs = substr(l, 1, eq - 1); rhs = substr(l, eq + 1)
      gsub(/[ \t"]/, "", lhs); rhs = strip(rhs)
      full = (tbl == "") ? lhs : tbl "." lhs
      if (full == "commit." k) { val = rhs }
      else if (full == "commit" && rhs ~ /^\{/) {
        inner = rhs; sub(/^\{/, "", inner); sub(/\}$/, "", inner)
        n = split(inner, parts, ",")
        for (i = 1; i <= n; i++) {
          p = parts[i]; e = index(p, "=")
          if (e == 0) continue
          pk = substr(p, 1, e - 1); pv = substr(p, e + 1)
          gsub(/[ \t"]/, "", pk); gsub(/[ \t]/, "", pv)
          if (pk == k) val = pv
        }
      }
    }
    END { print (val == "true") ? "true" : "false" }
  ' "${file}"
}

# 1) git show HEAD:.daihon.toml を TOML として読むと commit.approvals と commit.spikes がどちらも真
if ! git show HEAD:.daihon.toml > "${D}/toml.txt" 2> "${D}/show-err.txt"; then
  ng "git show HEAD:.daihon.toml が失敗した: $(head -c 200 "${D}/show-err.txt" | tr '\n' ' ')"
else
  for k in approvals spikes; do
    tv="$(toml_commit_true "${D}/toml.txt" "${k}")"
    if [ "${tv}" != "true" ]; then
      ng "HEAD の .daihon.toml を TOML として読むと commit.${k} が真でない"
    fi
  done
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
