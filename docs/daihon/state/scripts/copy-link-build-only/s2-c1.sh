#!/usr/bin/env bash
# daihon-check: copy-link-build-only/s2-c1
# def-hash: sha256:db9030b081e4c36985b8a741e16291cbe697703e9022ed9c9acfc45cfc21fd57
# Kantoku/README.md の写し（snapshot）の説明に、持ち込むのは target/・node_modules/・.tools/ だけで、
# ほかの git で無視しているフォルダは写しに無く、写しの中で書いたものは作業中のフォルダに現れないと書いてあるかを見る。
set -u
f="Kantoku/README.md"
if [ ! -f "${f}" ]; then
  echo "NG: ${f} が無い"
  exit 1
fi

# 写し（snapshot）の説明の段落（README は 1 段落 1 行）
para="$(grep -i 'snapshot' "${f}" | grep -i 'copy')"
if [ -z "${para}" ]; then
  echo "NG: README に写し（snapshot）の説明が見つからない"
  exit 1
fi

rc=0
# 持ち込むビルドの置き場 3 つ
for name in 'target' 'node_modules' '\.tools'; do
  if ! printf '%s\n' "${para}" | grep -q -E "(^|[^A-Za-z0-9_.-])${name}/"; then
    shown="$(printf '%s' "${name}" | tr -d '\\')"
    echo "NG: 写しの説明に ${shown}/ を持ち込むことが書いていない"
    rc=1
  fi
done

# 文に分ける
sentences="$(printf '%s\n' "${para}" | sed -e 's/\. /.\
/g' -e 's/; /;\
/g')"

# ほかの git で無視しているフォルダは写しに無い
if ! printf '%s\n' "${sentences}" | grep -i -E 'ignor' | grep -i -E '(other|rest|any other|all other|everything else)' \
     | grep -q -i -E "(([^a-z]|^)not (in|inside|part of|present|brought|carried|taken|linked|copied|put|there)|isn't|aren't|left out|absent|kept out|stays? out|excluded|skipped|missing|nothing else|([^a-z]|^)only)"; then
  echo "NG: ほかの git で無視しているフォルダは写しに無い（持ち込むのは 3 つだけ）ことが書いていない"
  rc=1
fi

# 写しの中で書いたものは作業中のフォルダに現れない
if ! printf '%s\n' "${sentences}" | grep -i -E '(written|write|writes|wrote|created|creates)' \
     | grep -i -E 'working (folder|tree|directory)' \
     | grep -q -i -E "(never|not|n't|no longer) +(appear|reach|show|leak|end up|land|turn up|get)"; then
  echo "NG: 写しの中で書いたものが作業中のフォルダに現れないことが書いていない"
  rc=1
fi

exit "${rc}"
