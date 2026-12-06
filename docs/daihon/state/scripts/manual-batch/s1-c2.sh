#!/usr/bin/env bash
# daihon-check: manual-batch/s1-c2
# def-hash: sha256:cae00e8fa6d4285c7969f65d2eeb9722b1e7ad08afeff383521bfe2f701acf5c
# 試験台（Daihon/examples/v2）の写しで kantoku manual --json を実行し、
# hotkey-resume の項目が groups に 1 つもないことを確かめる。
set -u

export PATH="${HOME}/Gekidan/.tools/bin:${HOME}/.cargo/bin:${PATH}"

src="Daihon/examples/v2"
if [ ! -d "${src}/daihon" ]; then
  src="${HOME}/Gekidan/Daihon/examples/v2"
fi
if [ ! -d "${src}/daihon" ]; then
  echo "試験台 Daihon/examples/v2 が見つからない" >&2
  exit 77
fi
for t in kantoku git jq; do
  if ! command -v "${t}" >/dev/null 2>&1; then
    echo "${t} が見つからない" >&2
    exit 77
  fi
done

# 前提: 試験台に hotkey-resume があり、人の確認の項目を持っている（なければ確かめる意味がない）
if ! grep -q '\[manual' "${src}/daihon/scenarios/hotkey-resume.md" 2>/dev/null; then
  echo "NG: 試験台に hotkey-resume の人の確認の項目がない（前提が崩れている）"
  exit 1
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

cp -R "${src}" "${d}/try-manual"
cd "${d}/try-manual" || { echo "NG: 作業コピーに入れない"; exit 1; }
git init -q
git add -A
git -c user.name=verify -c user.email=verify@example.invalid commit -qm base

# s1-c1 の続きとして、まず普通の形で一度出す
kantoku manual --root . >"${d}/first.txt" 2>&1

out="${d}/out.json"
kantoku manual --root . --json >"${out}" 2>"${d}/err.txt"
code=$?
if [ "${code}" -ne 0 ]; then
  echo "NG: kantoku manual --root . --json が終了コード ${code} で終わった: $(head -c 300 "${d}/err.txt" | tr '\n' ' ')"
  exit 1
fi

if ! jq -e '.groups | type == "array"' "${out}" >/dev/null 2>&1; then
  echo "NG: 出力の JSON に groups の配列がない"
  exit 1
fi

n="$(jq '[.groups[] | select(.scenario == "hotkey-resume") | (.items // [])[]] | length' "${out}")"
g="$(jq '[.groups[] | select(.scenario == "hotkey-resume")] | length' "${out}")"
if [ "${n}" != "0" ]; then
  echo "NG: groups に hotkey-resume の項目が ${n} 件ある"
  exit 1
fi

echo "OK: groups に hotkey-resume の項目はない（hotkey-resume のグループ ${g} 個、項目 0 件）"
exit 0
