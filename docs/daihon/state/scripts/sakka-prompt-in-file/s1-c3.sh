#!/usr/bin/env bash
# daihon-check: sakka-prompt-in-file/s1-c3
# def-hash: sha256:4c906ff638d86ba47b1c4913425ed0a2bdfaa41a993f2c5782776c9db28bb58c
# 既定の起動で、claude は短い文をシステムの指示の口と最後の引数の両方に、codex と agy は最後の引数だけに載せることを確かめる。
set -u

ROOT="$(pwd)"
SAKKA_BIN="${ROOT}/.tools/bin/sakka"
if [ ! -x "${SAKKA_BIN}" ]; then
  echo "sakka の実行ファイルが無い（.tools/bin/sakka）" >&2
  exit 77
fi
if ! command -v git >/dev/null 2>&1; then
  echo "git が無い" >&2
  exit 77
fi

W="$(mktemp -d)"
trap 'rm -rf "${W}"' EXIT
WR="$(cd "${W}" && pwd -P)"

export GIT_AUTHOR_NAME=tester GIT_AUTHOR_EMAIL=tester@example.invalid
export GIT_COMMITTER_NAME=tester GIT_COMMITTER_EMAIL=tester@example.invalid

# 見本を写して commit を 1 つ作る
cp -R "${ROOT}/Daihon/examples/v2" "${W}/app" || { echo "NG: 見本を写せない"; exit 1; }
(
  cd "${W}/app" &&
  git init -q &&
  git add -A &&
  git commit -q -m init
) || { echo "NG: 写しで git の commit を作れない"; exit 1; }

# 一覧をふくらませて commit する（s1-c1 と同じ）
list="${W}/app/daihon/scenarios.md"
if ! grep -q '^### セッション' "${list}"; then
  echo "NG: 写しの一覧に ### セッション の行が無い"
  exit 1
fi
awk '
  { print }
  !done && $0 ~ /^### セッション/ {
    for (i = 1; i <= 2000; i++) printf("- `pad-%04d` [P3] @solo-dev: ふくらませるための行 %04d\n", i, i)
    done = 1
  }
' "${list}" > "${W}/list.tmp" && mv "${W}/list.tmp" "${list}"
grep -q '`pad-2000`' "${list}" || { echo "NG: 一覧をふくらませられない"; exit 1; }
( cd "${W}/app" && git add -A && git commit -q -m pad ) || { echo "NG: ふくらませた一覧を commit できない"; exit 1; }

# 偽のエージェント（受け取った引数を 1 つずつ別のファイルに書いて 0 で終わる）
mkdir -p "${W}/fakebin" "${W}/calls"
cat > "${W}/fakebin/fake-agent" <<'EOF'
#!/bin/sh
W="$(cd "$(dirname "$0")/.." && pwd)"
n=$(cat "${W}/n" 2>/dev/null || echo 0)
n=$((n + 1))
echo "${n}" > "${W}/n"
d="${W}/calls/${n}"
mkdir -p "${d}/args"
basename "$0" > "${d}/name"
i=0
for a in "$@"; do
  i=$((i + 1))
  printf '%s' "${a}" > "${d}/args/${i}"
done
echo "${i}" > "${d}/argc"
exit 0
EOF
for a in claude codex agy; do
  cp "${W}/fakebin/fake-agent" "${W}/fakebin/${a}"
  chmod +x "${W}/fakebin/${a}"
done
rm -f "${W}/fakebin/fake-agent"

printf '## やってほしいこと\n\nセッションの一覧を見やすくしてほしい。\n' > "${W}/brief.md"

export SAKKA_AGENT_CMD=
export SAKKA_AGENT_ONESHOT_CMD=
export SAKKA_AGENT=
export PATH="${W}/fakebin:${ROOT}/.tools/bin:${PATH}"

count_calls() { cat "${W}/n" 2>/dev/null || echo 0; }

fail=0
ng() { echo "NG: $*"; fail=1; }

# 1 つのコマンドのあいだに起きた回に、ラベルを付ける
label_calls() {
  # $1: 前の数、$2: エージェント、$3: コマンド
  local from="$1" to k
  to="$(count_calls)"
  if [ "${to}" -le "${from}" ]; then
    ng "${2} の ${3} で偽の ${2} が起動していない"
    return
  fi
  k=$((from + 1))
  while [ "${k}" -le "${to}" ]; do
    echo "$3" > "${W}/calls/${k}/label"
    k=$((k + 1))
  done
}

cd "${W}/app" || exit 1
for a in claude codex agy; do
  b="$(count_calls)"
  sakka write --agent "${a}" --no-commit --root . < /dev/null > "${W}/out-write-${a}.txt" 2>&1
  label_calls "${b}" "${a}" write
  b="$(count_calls)"
  sakka add "セッションに色を付ける" --agent "${a}" --yes --no-commit --root . < /dev/null > "${W}/out-add-${a}.txt" 2>&1
  label_calls "${b}" "${a}" add
  b="$(count_calls)"
  sakka brief "${W}/brief.md" --agent "${a}" --json --no-commit --root . < /dev/null > "${W}/out-brief-${a}.txt" 2>&1
  label_calls "${b}" "${a}" brief
done
cd "${ROOT}" || exit 1

P1="${W}/app/.daihon/sakka/prompts/"
P2="${WR}/app/.daihon/sakka/prompts/"

# ファイルの中身に、写しの .daihon/sakka/prompts/ の下の場所があるか
has_loc() {
  local c
  c="$(cat "$1")"
  case "${c}" in
    *"${P1}"[!\ ]*|*"${P2}"[!\ ]*|*.daihon/sakka/prompts/[!\ ]*) return 0 ;;
  esac
  return 1
}

total="$(count_calls)"
k=1
while [ "${k}" -le "${total}" ]; do
  d="${W}/calls/${k}"
  label="$(cat "${d}/label" 2>/dev/null || echo '?')"
  name="$(cat "${d}/name" 2>/dev/null || echo '?')"
  argc="$(cat "${d}/argc" 2>/dev/null || echo 0)"
  tag="${k} 回め（${name} ${label}）"

  if [ "${argc}" -lt 1 ]; then
    ng "${tag} に引数が無い"
    k=$((k + 1))
    continue
  fi
  last="${d}/args/${argc}"

  # --append-system-prompt と同じ引数の位置
  asp=0
  i=1
  while [ "${i}" -le "${argc}" ]; do
    if [ "$(cat "${d}/args/${i}")" = "--append-system-prompt" ]; then
      asp="${i}"
      break
    fi
    i=$((i + 1))
  done

  case "${name}" in
    claude)
      if [ "${asp}" -eq 0 ]; then
        ng "${tag} に --append-system-prompt と同じ引数が無い"
      else
        nx=$((asp + 1))
        if [ "${nx}" -gt "${argc}" ]; then
          ng "${tag} の --append-system-prompt の次の引数が無い"
        else
          nf="${d}/args/${nx}"
          sz="$(wc -c < "${nf}" | tr -d ' ')"
          if [ "${sz}" -gt 16384 ]; then
            ng "${tag} の --append-system-prompt の次の引数が ${sz} バイトで 16384 を超える"
          fi
          if ! has_loc "${nf}"; then
            ng "${tag} の --append-system-prompt の次の引数に 写しの .daihon/sakka/prompts/ の下の場所が無い"
          fi
          if ! grep -qF -- '読み直' "${nf}"; then
            ng "${tag} の --append-system-prompt の次の引数に 読み直 の語が無い"
          fi
        fi
      fi
      if [ ! -s "${last}" ]; then
        ng "${tag} の最後の引数が空"
      elif ! has_loc "${last}"; then
        ng "${tag} の最後の引数に 写しの .daihon/sakka/prompts/ の下の場所が無い"
      fi
      ;;
    codex|agy)
      if [ "${asp}" -ne 0 ]; then
        ng "${tag} の引数 ${asp} が --append-system-prompt と同じ"
      fi
      if ! has_loc "${last}"; then
        ng "${tag} の最後の引数に 写しの .daihon/sakka/prompts/ の下の場所が無い"
      fi
      if ! grep -qF -- '読み直' "${last}"; then
        ng "${tag} の最後の引数に 読み直 の語が無い"
      fi
      ;;
    *)
      ng "${tag} の起動したエージェントの名前が分からない"
      ;;
  esac
  k=$((k + 1))
done

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
exit 0
