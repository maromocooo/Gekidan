#!/usr/bin/env bash
# daihon-check: portable-scripts/s1-c2
# def-hash: sha256:fa7f9ff710a67600784d488a365a04111d8183d7f7a0a9db20a6981914e3fb5b
# 強いモデルに再実行用スクリプトを書かせる指示（strong.rs と、そこから入れる決まりの文）に、
# OS に依存するコマンドを避けることと、使うときは別の OS では終了コード 77 で抜けることがあるか確かめる。
set -u

src="Kantoku/crates/kantoku-core/src"
strong="${src}/watch/strong.rs"

if [ ! -f "${strong}" ]; then
  echo "NG: ${strong} が無い"
  exit 1
fi

# 1) strong.rs に直接書いてあれば、それでよい
if grep -q 'OS に依存' "${strong}" \
   && grep 'OS に依存' "${strong}" | grep -q '77' \
   && grep 'OS に依存' "${strong}" | grep -q '避け'; then
  # テストの assert だけでなく、指示の文字列として入っているか（const か format の中）
  if grep -E '"[^"]*OS に依存[^"]*避け[^"]*77' "${strong}" >/dev/null; then
    exit 0
  fi
fi

# 2) 決まりの文を持つ const を探し、strong.rs がそれを頼みに入れているか確かめる
names="$(grep -rhE 'const [A-Z_][A-Z0-9_]*: *&str *= *"[^"]*OS に依存[^"]*' "${src}" \
  | grep '避け' | grep '77' \
  | sed -E 's/.*const ([A-Z_][A-Z0-9_]*).*/\1/' | sort -u)"

if [ -z "${names}" ]; then
  echo "NG: OS に依存するコマンドを避け、別の OS では終了コード 77 で抜ける、という決まりの文が見つからない"
  exit 1
fi

for n in ${names}; do
  if grep -E "(^|[^A-Za-z0-9_])${n}([^A-Za-z0-9_]|\$)" "${strong}" | grep -vE '^\s*//' | grep -vE 'assert' >/dev/null; then
    exit 0
  fi
done

echo "NG: 決まりの文（${names}）が strong.rs の強いモデルへの頼みに入っていない"
exit 1
