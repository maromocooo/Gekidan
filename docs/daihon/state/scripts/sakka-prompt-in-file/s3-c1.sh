#!/usr/bin/env bash
# daihon-check: sakka-prompt-in-file/s3-c1
# def-hash: sha256:7a8e49b56a2de5430e40989305d5bb9434a1569a94b61f16dc09cd482bee2090
# Sakka の arg_size のテストが通り、既定のテンプレートの {kickoff} を {prompt} に替えた写しでは落ちることを確かめる。
set -u

export PATH="${PATH}:${HOME}/.cargo/bin"
if ! command -v cargo >/dev/null 2>&1; then
  echo "cargo が見つからないので実行できない" >&2
  exit 77
fi
if [ ! -f Sakka/Cargo.toml ] || [ ! -f Sakka/src/agent.rs ]; then
  echo "NG: Sakka/Cargo.toml か Sakka/src/agent.rs が無い"
  exit 1
fi

W="$(mktemp -d)"
trap 'rm -rf "${W}"' EXIT

# 1 つ目: Sakka/ の中で cargo test --locked arg_size
(cd Sakka && cargo test --locked arg_size) > "${W}/out1.txt" 2>&1
code1=$?

# 2 つ目: target/ を除いて写し、src/agent.rs の {kickoff} を全部 {prompt} に替えて実行
mkdir "${W}/Sakka"
for e in Sakka/* Sakka/.[!.]* Sakka/..?*; do
  [ -e "${e}" ] || continue
  [ "$(basename "${e}")" = target ] && continue
  cp -R "${e}" "${W}/Sakka/"
done
sed 's/{kickoff}/{prompt}/g' "${W}/Sakka/src/agent.rs" > "${W}/agent.rs.new" && mv "${W}/agent.rs.new" "${W}/Sakka/src/agent.rs"
(cd "${W}/Sakka" && CARGO_TARGET_DIR="${W}/target" cargo test --locked arg_size) > "${W}/out2.txt" 2>&1
code2=$?

ng=0
if [ "${code1}" -ne 0 ]; then
  echo "NG: 1 つ目の cargo test --locked arg_size の終了コードが 0 でない（${code1}）"
  tail -n 20 "${W}/out1.txt" >&2
  ng=1
fi
if ! grep -E 'test result: ok\. [0-9]+ passed' "${W}/out1.txt" | grep -Eq 'ok\. 0*[1-9][0-9]* passed'; then
  echo "NG: 1 つ目の出力に passed が 1 以上の test result: ok の行が無い"
  ng=1
fi
if [ "${code2}" -eq 0 ]; then
  echo "NG: {kickoff} を {prompt} に替えた写しで cargo test --locked arg_size が終了コード 0 で通った"
  ng=1
fi
if ! grep -Eq '^test [^ ]*arg_size[^ ]* \.\.\. FAILED' "${W}/out2.txt"; then
  echo "NG: 2 つ目の出力に、名前に arg_size を含むテストの FAILED の行が無い"
  tail -n 20 "${W}/out2.txt" >&2
  ng=1
fi

exit "${ng}"
