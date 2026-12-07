#!/usr/bin/env bash
# daihon-check: spike-first/s1-c3
# def-hash: sha256:09f99b234aef20dc90821daca987b8550ccbb87ec2b030cddabbf4750dd0b978
# 先行調査 global-hotkey が未決のあいだ、daihon context --scenario hotkey-resume に依存待ちが出るか
set -u
export PATH="${HOME}/Gekidan/.tools/bin:${HOME}/.cargo/bin:${PATH}"

src="${HOME}/Gekidan/Daihon/examples/v2"
sample="${HOME}/Gekidan/Daihon/examples/sample-project"
for t in daihon kantoku git; do
  if ! command -v "${t}" >/dev/null 2>&1; then
    echo "${t} が見つからないので実行できない"; exit 77
  fi
done
if [ ! -d "${src}" ]; then
  echo "見本 Daihon/examples/v2 が見つからないので実行できない"; exit 77
fi

mkdir -p "${HOME}/Gekidan/.tmp"
d="$(mktemp -d "${HOME}/Gekidan/.tmp/verify-spike-first-s1c3.XXXXXX")"
trap 'rm -rf "${d}"' EXIT
w="${d}/try-spike-first"
cp -R "${src}" "${w}" || { echo "NG: 見本を写せない"; exit 1; }
cd "${w}" || exit 1
git init -q && git add -A \
  && git -c user.name=verify -c user.email=verify@example.invalid commit -qm base \
  || { echo "NG: git の準備に失敗した"; exit 1; }

# s1-c1・s1-c2 の手順（続けて行う前提。結果はここでは見ない）
kantoku spike list --root . >/dev/null 2>&1
KANTOKU_STRONG_MODEL=none PATH="${sample}:${PATH}" \
  kantoku watch --root . --once --force --no-model --json >/dev/null 2>&1

# s1-c3 の手順
out="$(daihon context --scenario hotkey-resume 2>&1)"
code=$?
printf '%s\n' "${out}"
echo "daihon context の終了コード: ${code}"

if ! printf '%s\n' "${out}" | grep -qF '依存待ち: spike:global-hotkey（結果が出るまで着手しない）'; then
  echo "NG: 「依存待ち: spike:global-hotkey（結果が出るまで着手しない）」が出ない"
  exit 1
fi
exit 0
