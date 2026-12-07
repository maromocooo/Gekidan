#!/usr/bin/env bash
# daihon-check: spike-first/s1-c2
# def-hash: sha256:dfb10458ae84072cd15259ffaf997a3d801f2f8831ec5fb10af4e6e4fc45904a
# 先行調査 global-hotkey が未決のあいだ、kantoku watch の結果に hotkey-resume のチェックが出ないか
set -u
export PATH="${HOME}/Gekidan/.tools/bin:${HOME}/.cargo/bin:${PATH}"

src="${HOME}/Gekidan/Daihon/examples/v2"
sample="${HOME}/Gekidan/Daihon/examples/sample-project"
if ! command -v kantoku >/dev/null 2>&1; then
  echo "kantoku が見つからないので実行できない"; exit 77
fi
if ! command -v jq >/dev/null 2>&1; then
  echo "jq が見つからないので実行できない"; exit 77
fi
if [ ! -d "${src}" ]; then
  echo "見本 Daihon/examples/v2 が見つからないので実行できない"; exit 77
fi

mkdir -p "${HOME}/Gekidan/.tmp"
d="$(mktemp -d "${HOME}/Gekidan/.tmp/verify-spike-first-s1c2.XXXXXX")"
trap 'rm -rf "${d}"' EXIT
w="${d}/try-spike-first"
cp -R "${src}" "${w}" || { echo "NG: 見本を写せない"; exit 1; }
cd "${w}" || exit 1
git init -q && git add -A \
  && git -c user.name=verify -c user.email=verify@example.invalid commit -qm base \
  || { echo "NG: git の準備に失敗した"; exit 1; }

# s1-c1 の手順（続けて行う前提）
kantoku spike list --root . >/dev/null 2>&1

# s1-c2 の手順（watch の終了コードはほかのシナリオの結果で変わるので見ない）
KANTOKU_STRONG_MODEL=none PATH="${sample}:${PATH}" \
  kantoku watch --root . --once --force --no-model --json >"${d}/out.json" 2>"${d}/err.txt"
code=$?
echo "kantoku watch の終了コード: ${code}"

if ! jq -e '.checks | type == "array"' "${d}/out.json" >/dev/null 2>&1; then
  echo "NG: kantoku watch の出力が、checks を持つ JSON になっていない（終了コード ${code}）"
  head -n 5 "${d}/err.txt"
  exit 1
fi

# 結果のチェック（checks と report.verify.checks）のうち hotkey-resume のもの
hits="$(jq -r '[(.checks // [])[], (.report.verify.checks // [])[]]
  | map(select(.scenario == "hotkey-resume")) | .[] | "\(.scenario)/\(.check)"' "${d}/out.json")"
jq -r '[(.checks // [])[] | "\(.scenario)/\(.check): \(.result)"] | .[]' "${d}/out.json"
if [ -n "${hits}" ]; then
  echo "NG: 結果のチェックに hotkey-resume のものがある: $(printf '%s' "${hits}" | tr '\n' ' ')"
  exit 1
fi
echo "hotkey-resume のチェックは結果に 1 つもない"
exit 0
