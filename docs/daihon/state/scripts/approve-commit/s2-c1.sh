#!/usr/bin/env bash
# daihon-check: approve-commit/s2-c1
# def-hash: sha256:83974b403bc1db2847597360162c18269ee757b43763e5b856c14776e142ff6b
# 設定が無い・真偽値でないときは commit せず、承認だけ記録して自分で打つコマンドを出す

if [ -n "${DAIHON_AGENT:-}" ]; then
  echo "DAIHON_AGENT が付いているので、この環境では確かめられない"
  exit 77
fi

ROOT="$(pwd)"
D0="$(mktemp -d)"
trap 'rm -rf "${D0}"' EXIT

fail=0
ng() { echo "NG: $*"; fail=1; }

export PATH="${ROOT}/.tools/bin:${PATH}" GIT_AUTHOR_NAME=approver GIT_AUTHOR_EMAIL=approver@example.invalid GIT_COMMITTER_NAME=approver GIT_COMMITTER_EMAIL=approver@example.invalid

# $1: 名前（a / b）、$2: .daihon.toml に足す設定（空なら足さない）
run_case() {
  name="$1"
  conf="$2"
  D="${D0}/${name}"
  mkdir -p "${D}"
  cp -R "${ROOT}/Daihon/examples/v2" "${D}/app" || { ng "(${name}) 見本を写せない"; return; }
  (
    cd "${D}/app" || { echo "NG: (${name}) 写した先に入れない"; exit 1; }
    if [ -n "${conf}" ]; then
      printf '%s' "${conf}" >> .daihon.toml
    fi
    git init -q -b dev && git add -A \
      && git -c user.name=t -c user.email=t@example.invalid commit -qm base \
      || { echo "NG: (${name}) 準備の commit に失敗した"; exit 1; }

    f=0
    daihon approve persona two-machine-dev > "${D}/out.txt" 2>&1
    code=$?
    echo "(${name}) exit=${code}"
    [ "${code}" -eq 0 ] || { echo "NG: (${name}) daihon approve の終了コードが ${code}"; f=1; }

    cnt="$(git rev-list --count HEAD 2>/dev/null)"
    [ "${cnt}" = "1" ] || { echo "NG: (${name}) commit の数が 1 でない（${cnt}）"; f=1; }

    st="$(git status --porcelain 2>/dev/null)"
    printf '%s\n' "${st}" | grep -qF 'daihon/state/approvals.json' \
      || { echo "NG: (${name}) git status --porcelain に daihon/state/approvals.json の行が無い"; f=1; }

    daihon status > "${D}/status.txt" 2>&1
    stc=$?
    echo "(${name}) st=${stc}"
    [ "${stc}" -eq 0 ] || { echo "NG: (${name}) daihon status の終了コードが ${stc}"; f=1; }
    grep -F 'two-machine-dev' "${D}/status.txt" | grep -qF '承認済み' \
      || { echo "NG: (${name}) daihon status で two-machine-dev が承認済みでない"; f=1; }

    grep -qF 'daihon/state/approvals.json' "${D}/out.txt" \
      || { echo "NG: (${name}) out.txt に daihon/state/approvals.json が無い"; f=1; }
    grep -qF 'git commit' "${D}/out.txt" \
      || { echo "NG: (${name}) out.txt に git commit が無い"; f=1; }

    if [ "${f}" -ne 0 ]; then
      echo "--- (${name}) out.txt ---"; cat "${D}/out.txt"
      echo "--- (${name}) git status ---"; printf '%s\n' "${st}"
      exit 1
    fi
    exit 0
  ) || fail=1
}

run_case a ""
run_case b "$(printf '\n[commit]\napprovals = "yes"\n')"

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
echo "OK"
exit 0
