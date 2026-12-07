#!/usr/bin/env bash
# daihon-check: linux-ci-pass/s2-c3
# def-hash: sha256:f9bf596b940f615bee10078005a7e4b239ebb1d1913d5bd2bcb0d07fc186077a
# Sakka の origin/main の先頭 commit に対する ci.yml の push の run と job のステップを
# GitHub の公開 API（認証なし）で読み、run と、ビルドとテストのステップが success か確かめる。
set -u

for t in git curl jq; do
  if ! command -v "${t}" >/dev/null 2>&1; then
    echo "${t} が無いので確かめられない"
    exit 77
  fi
done

repo="${HOME}/Gekidan/Sakka"
if [ ! -d "${repo}" ]; then
  repo="Sakka"
fi
if ! git -C "${repo}" rev-parse --git-dir >/dev/null 2>&1; then
  echo "Sakka のリポジトリが見つからない"
  exit 77
fi

url="$(git -C "${repo}" remote get-url origin 2>/dev/null || true)"
slug="$(printf '%s\n' "${url}" | sed -E -n 's#^(git@github\.com:|ssh://git@github\.com/|https?://github\.com/)([^/]+/[^/]+)$#\2#p' | sed -E 's#\.git$##')"
if [ -z "${slug}" ]; then
  echo "origin の URL（GitHub でない）から所有者とリポジトリ名が取れないので確かめられない"
  exit 77
fi

# origin/main を最新にする（届かなければ手元の origin/main で確かめる）
git -C "${repo}" fetch -q origin >/dev/null 2>&1 || true

sha="$(git -C "${repo}" rev-parse origin/main 2>/dev/null || true)"
if [ -z "${sha}" ]; then
  echo "NG: origin/main の先頭の commit が取れない"
  exit 1
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

api() {
  # $1 = URL, $2 = 出力先。HTTP の状態コードを返す（認証なし）
  curl -sS -L -o "$2" -w '%{http_code}' \
    -H 'Accept: application/vnd.github+json' \
    -H 'User-Agent: kantoku-verify' "$1" 2>/dev/null || echo "000"
}

code="$(api "https://api.github.com/repos/${slug}/actions/workflows/ci.yml/runs?head_sha=${sha}&event=push&per_page=100" "${d}/runs.json")"
case "${code}" in
  200) ;;
  000) echo "GitHub の API に届かない（ネットワークが無い）"; exit 77 ;;
  403|429) echo "GitHub の API の回数制限で読めない（HTTP ${code}）"; exit 77 ;;
  *) echo "NG: ci.yml の run の一覧が読めない（HTTP ${code}）"; exit 1 ;;
esac

run_id="$(jq -r --arg s "${sha}" '[.workflow_runs[]? | select(.head_sha == $s and .event == "push")] | sort_by(.created_at) | last | .id // empty' "${d}/runs.json")"
if [ -z "${run_id}" ]; then
  echo "NG: origin/main の先頭 ${sha} に対する ci.yml の push の run が無い"
  exit 1
fi
concl="$(jq -r --argjson i "${run_id}" '.workflow_runs[] | select(.id == $i) | .conclusion // "null"' "${d}/runs.json")"
status="$(jq -r --argjson i "${run_id}" '.workflow_runs[] | select(.id == $i) | .status // "null"' "${d}/runs.json")"
if [ "${concl}" != "success" ]; then
  echo "NG: run ${run_id} の conclusion が success でない（status=${status}, conclusion=${concl}）"
  exit 1
fi

code="$(api "https://api.github.com/repos/${slug}/actions/runs/${run_id}/jobs?per_page=100" "${d}/jobs.json")"
case "${code}" in
  200) ;;
  000) echo "GitHub の API に届かない（ネットワークが無い）"; exit 77 ;;
  403|429) echo "GitHub の API の回数制限で読めない（HTTP ${code}）"; exit 77 ;;
  *) echo "NG: run ${run_id} の job が読めない（HTTP ${code}）"; exit 1 ;;
esac

# すべての job のステップを「名前<TAB>conclusion」で並べる
jq -r '.jobs[]? | .steps[]? | "\(.name)\t\(.conclusion // "null")"' "${d}/jobs.json" > "${d}/steps.tsv"

fail=0
# $1 = 見出し, $2 = ステップ名に当てる正規表現, $3 = 見つからないときの予備の正規表現（大文字小文字を区別しない）
need() {
  local label="$1" re="$2" re2="$3" hits bad
  hits="$(grep -i -E -- "${re}" "${d}/steps.tsv" || true)"
  if [ -z "${hits}" ]; then
    hits="$(grep -i -E -- "${re2}" "${d}/steps.tsv" || true)"
  fi
  if [ -z "${hits}" ]; then
    echo "NG: run ${run_id} に ${label} のステップが無い"
    fail=1
    return
  fi
  bad="$(printf '%s\n' "${hits}" | awk -F '\t' '$2 != "success" { print $1 " = " $2 }' | head -n 1)"
  if [ -n "${bad}" ]; then
    echo "NG: run ${run_id} の ${label} のステップが success でない（${bad}）"
    fail=1
  fi
}

need "ビルド" '^[^	]*cargo build[^	]*	' '^build[^	]*	'
need "テスト" '^[^	]*cargo test[^	]*	' '^test[^	]*	'

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
echo "run ${run_id}（${sha}）は success で、ビルドとテストのステップがどちらも success"
exit 0
