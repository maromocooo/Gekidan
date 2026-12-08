#!/usr/bin/env bash
# daihon-check: gekidan-outside-source/s3-c1
# def-hash: sha256:68ae826712fac7febe5e8b79ef2946182c6dbb56ccb2b84c2134a6b636e457dd
# Kantoku/README.ja.md と Kantoku/README.md の gekidan/Cargo.toml を含む行の文を確かめる。
set -u

ja="Kantoku/README.ja.md"
en="Kantoku/README.md"
if ! command -v perl >/dev/null 2>&1; then
  echo "perl が無いので確かめられない"
  exit 77
fi
for f in "${ja}" "${en}"; do
  if [ ! -f "${f}" ]; then
    echo "NG: ${f} が無い"
    exit 1
  fi
done

ja_lines="$(grep -F 'gekidan/Cargo.toml' "${ja}" || true)"
en_lines="$(grep -F 'gekidan/Cargo.toml' "${en}" || true)"
if [ -z "${ja_lines}" ]; then
  echo "NG: ${ja} に gekidan/Cargo.toml を含む行が無い"
  exit 1
fi
if [ -z "${en_lines}" ]; then
  echo "NG: ${en} に gekidan/Cargo.toml を含む行が無い"
  exit 1
fi

rc=0

# 日本語: 句点で区切った文のうち gekidan/Cargo.toml を含む文に「外」がある
if ! printf '%s\n' "${ja_lines}" | perl -CSD -Mutf8 -ne '
  chomp;
  for my $s (split /。/, $_) {
    if (index($s, "gekidan/Cargo.toml") >= 0) {
      if (index($s, "外") < 0) { $bad = 1; }
    }
  }
  END { exit($bad ? 1 : 0); }
'; then
  echo "NG: ${ja} の gekidan/Cargo.toml を含む文に「外」が無い"
  rc=1
fi

# 英語: ". " で区切った文のうち gekidan/Cargo.toml を含む文に outside がある
if ! printf '%s\n' "${en_lines}" | perl -CSD -ne '
  chomp;
  for my $s (split /\. /, $_) {
    if (index($s, "gekidan/Cargo.toml") >= 0) {
      if (index($s, "outside") < 0) { $bad = 1; }
    }
  }
  END { exit($bad ? 1 : 0); }
'; then
  echo "NG: ${en} の gekidan/Cargo.toml を含む文に outside が無い"
  rc=1
fi

# 英語の行にひらがなとカタカナが無い
if printf '%s\n' "${en_lines}" | perl -CSD -ne 'if (/[\p{Hiragana}\p{Katakana}]/) { $hit = 1; } END { exit($hit ? 0 : 1); }'; then
  echo "NG: ${en} の gekidan/Cargo.toml を含む行にひらがなかカタカナがある"
  rc=1
fi

exit "${rc}"
