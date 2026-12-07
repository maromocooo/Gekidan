#!/usr/bin/env bash
# daihon-check: portable-scripts/s1-c2
# def-hash: sha256:dc04c6347eb859e79adefbdefbdf93f11adc3479c07608be3850e8f88ce85dac
# 強いモデルに再実行用スクリプトを書かせる指示（Kantoku の origin/dev）に、
# OS に依存するコマンドを避けることと、別の OS では終了コード 77 で抜けることがあるか確かめる。
set -u

repo="${HOME}/Gekidan/Kantoku"
if [ ! -d "${repo}/.git" ] && [ ! -f "${repo}/.git" ]; then
  echo "Kantoku のリポジトリが見つからないので確かめられない" >&2
  exit 77
fi
if ! git -C "${repo}" fetch -q origin; then
  echo "origin を fetch できないので確かめられない" >&2
  exit 77
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

if ! git -C "${repo}" show origin/dev:crates/kantoku-core/src/watch/strong.rs > "${d}/strong.rs"; then
  echo "NG: origin/dev に crates/kantoku-core/src/watch/strong.rs が無い"
  exit 1
fi

# 指示の文は strong.rs と、そこから組み込まれる決まり（watch/ のほかのファイル、agent_runs.rs）に分かれている。
: > "${d}/prompt.txt"
cat "${d}/strong.rs" >> "${d}/prompt.txt"
for f in $(git -C "${repo}" ls-tree -r --name-only origin/dev -- crates/kantoku-core/src/watch crates/kantoku-core/src/agent_runs.rs crates/kantoku-core/src/agent_runs); do
  case "${f}" in
    *.rs) git -C "${repo}" show "origin/dev:${f}" >> "${d}/prompt.txt" 2>/dev/null ;;
  esac
done

ok=0
if ! grep -E 'OS' "${d}/prompt.txt" | grep -E '依存' | grep -qE '避け'; then
  echo "NG: 指示の文に「OS に依存するコマンドを避ける」決まりが無い"
  ok=1
fi
if ! grep -E 'OS' "${d}/prompt.txt" | grep -qE '77'; then
  echo "NG: 指示の文に「別の OS では終了コード 77 で抜ける」決まりが無い"
  ok=1
fi
exit "${ok}"
