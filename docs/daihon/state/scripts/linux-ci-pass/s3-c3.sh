#!/usr/bin/env bash
# daihon-check: linux-ci-pass/s3-c3
# def-hash: sha256:f40088274ecf8d012fd7b2cdf789e2de4f58b2144f3d21429865a4f86ea0c34a
# Kantoku の README.md・README.ja.md（origin/dev）と Gekidan の README.md（origin/main）に、
# 「デスクトップのアプリは macOS のみ。見張りと CLI は Linux でも動く」が一文で書いてあるか確かめる。
set -u

g="${HOME}/Gekidan"
k="${g}/Kantoku"
if [ ! -d "${g}/.git" ] && [ ! -f "${g}/.git" ]; then
  echo "~/Gekidan が無いので、この環境では確かめられない"
  exit 77
fi
if [ ! -d "${k}/.git" ] && [ ! -f "${k}/.git" ]; then
  echo "~/Gekidan/Kantoku が無いので、この環境では確かめられない"
  exit 77
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

# Kantoku の origin/dev を新しくしておく（失敗しても手元の origin/dev で確かめる）
git -C "${k}" fetch -q origin >/dev/null 2>&1 || true

if ! git -C "${k}" show origin/dev:README.md > "${d}/k-en.md" 2>"${d}/err"; then
  echo "NG: Kantoku の origin/dev:README.md を読めない: $(head -n 1 "${d}/err")"
  exit 1
fi
if ! git -C "${k}" show origin/dev:README.ja.md > "${d}/k-ja.md" 2>"${d}/err"; then
  echo "NG: Kantoku の origin/dev:README.ja.md を読めない: $(head -n 1 "${d}/err")"
  exit 1
fi
if ! git -C "${g}" fetch -q origin 2>"${d}/err"; then
  echo "Gekidan の origin を fetch できない（ネットワークなど）ので確かめられない: $(head -n 1 "${d}/err")"
  exit 77
fi
if ! git -C "${g}" show origin/main:README.md > "${d}/g-en.md" 2>"${d}/err"; then
  echo "NG: Gekidan の origin/main:README.md を読めない: $(head -n 1 "${d}/err")"
  exit 1
fi

# 英語: 1 行（一文）の中に、desktop app / macOS only / watcher / CLI か command-line / Linux がそろう
check_en() {
  grep -i 'desktop app' "$1" \
    | grep -i 'macOS only' \
    | grep -i 'watcher' \
    | grep -i -E 'CLI|command-line' \
    | grep -i 'Linux' \
    | grep -q .
}
# 日本語: 1 行（一文）の中に、デスクトップのアプリ / macOS のみ（だけ） / 見張り / CLI / Linux でも動く がそろう
check_ja() {
  grep 'デスクトップ' "$1" \
    | grep -E 'macOS ?(のみ|だけ)' \
    | grep '見張り' \
    | grep 'CLI' \
    | grep -E 'Linux ?でも動' \
    | grep -q .
}

rc=0
if ! check_en "${d}/k-en.md"; then
  echo "NG: Kantoku の README.md に「desktop app は macOS only、watcher と CLI は Linux でも動く」という一文が無い"
  rc=1
fi
if ! check_ja "${d}/k-ja.md"; then
  echo "NG: Kantoku の README.ja.md に「デスクトップのアプリは macOS のみ、見張りと CLI は Linux でも動く」という一文が無い"
  rc=1
fi
if ! check_en "${d}/g-en.md"; then
  echo "NG: Gekidan の origin/main の README.md に「desktop app は macOS only、watcher と CLI は Linux でも動く」という一文が無い"
  rc=1
fi
exit "${rc}"
