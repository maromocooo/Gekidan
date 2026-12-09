#!/usr/bin/env bash
# daihon-check: script-start-busy-retry/s1-c2
# def-hash: sha256:0268d9fd1c65182dc604ba05ba4cdb30c79b5f02c0b2adcb5cc29bf9c1f0005d
# 再実行用スクリプトの起動が Text file busy で断られたときだけ、待ってやり直す作りか（ソースを読む形の近似）
set -u
src="Kantoku/crates/kantoku-core/src"
if [ ! -f "${src}/watch/verify.rs" ] || [ ! -f "${src}/process.rs" ]; then
  echo "NG: ${src}/watch/verify.rs または process.rs が無い"
  exit 1
fi
d="$(mktemp -d)"; trap 'rm -rf "${d}"' EXIT
ng=0

# テスト用のモジュール（#[cfg(test)] より後ろ）を除いた本体だけを集める
for f in $(find "${src}" -name '*.rs'); do
  awk '/^#\[cfg\(test\)\]/{exit} {print}' "${f}" >> "${d}/body.rs"
done

# 1) Text file busy の見分け（ExecutableFileBusy か ETXTBSY のエラー番号）
if ! grep -q -E 'ExecutableFileBusy|ETXTBSY|raw_os_error\(\) *== *Some\( *26 *\)|Some\( *26 *\)' "${d}/body.rs"; then
  echo "NG: kantoku-core の本体に Text file busy（ExecutableFileBusy / ETXTBSY）を見分けてやり直す所が無い"
  ng=1
fi

# 2) 断られ続けたときの理由に「Text file busy」が入る
if ! grep -q 'Text file busy' "${d}/body.rs"; then
  echo "NG: 断られ続けたときの理由に「Text file busy」を出す所が kantoku-core の本体に無い"
  ng=1
fi

# 3) 再実行用スクリプトの起動（run_script）の側から、やり直しの作りが使われている
awk '/^pub\(crate\) fn run_script\(/{p=1} p{print} p&&/^}/{exit}' "${src}/watch/verify.rs" > "${d}/run_script.rs"
if [ ! -s "${d}/run_script.rs" ]; then
  echo "NG: verify.rs に run_script が見つからない"
  ng=1
elif ! grep -q -i -E 'busy|retry|retries|attempt|やり直' "${d}/run_script.rs" "${src}/process.rs" ; then
  echo "NG: run_script / process.rs の起動の所に、やり直し（retry / attempt）の作りが無い"
  ng=1
fi

# 4) 新しいパッケージを足していない（72cceec の Cargo.lock と比べる）
if git -C Kantoku cat-file -e 72cceec:Cargo.lock 2>/dev/null; then
  git -C Kantoku show 72cceec:Cargo.lock | grep '^name = ' | sort -u > "${d}/base.txt"
  grep '^name = ' Kantoku/Cargo.lock | sort -u > "${d}/now.txt"
  added="$(comm -13 "${d}/base.txt" "${d}/now.txt")"
  if [ -n "${added}" ]; then
    echo "NG: Cargo.lock に新しいパッケージが増えた: $(echo "${added}" | tr '\n' ' ')"
    ng=1
  fi
else
  echo "比べる元の commit 72cceec が無いので、この環境では確かめられない" >&2
  exit 77
fi

exit "${ng}"
