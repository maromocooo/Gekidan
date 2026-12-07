#!/usr/bin/env bash
# daihon-check: write-script/s2-c1
# def-hash: sha256:1f5bc524386c93d05a3b4bee8633281855140e5ea6b3ce29b99900f2bc60ecac
# 状態（state/）に書き込む偽の Sakka で sakka write を走らせ、締めに注意と変わったファイルが出るかを確かめる。
set -u

export PATH="${HOME}/Gekidan/.tools/bin:${HOME}/.cargo/bin:${PATH}"

if ! command -v sakka >/dev/null 2>&1; then
  echo "sakka が見つからないため、この環境では実行できない"
  exit 77
fi
if ! command -v daihon >/dev/null 2>&1; then
  echo "daihon が見つからないため、この環境では実行できない"
  exit 77
fi

src="Daihon/examples/v2"
if [ ! -d "${src}/daihon" ]; then
  src="${HOME}/Gekidan/Daihon/examples/v2"
fi
if [ ! -d "${src}/daihon" ]; then
  echo "見本 Daihon/examples/v2 が見つからないため、この環境では実行できない"
  exit 77
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

w="${d}/try-write"
cp -R "${src}" "${w}" || { echo "NG: 見本を一時フォルダに写せない"; exit 1; }

cd "${w}" || { echo "NG: 一時フォルダに入れない"; exit 1; }
git init -q
git add -A
git -c user.name=verify -c user.email=verify@example.invalid commit -qm base || { echo "NG: 見本の base commit が作れない"; exit 1; }

out="$(SAKKA_AGENT_CMD="sh -c 'echo >> daihon/state/approvals.json'" \
  GIT_AUTHOR_NAME=verify GIT_AUTHOR_EMAIL=verify@example.invalid \
  GIT_COMMITTER_NAME=verify GIT_COMMITTER_EMAIL=verify@example.invalid \
  sakka write --root . 2>&1)"
code=$?
printf '%s\n' "${out}"
echo "(sakka write の終了コード: ${code})"

fail=0
if ! printf '%s\n' "${out}" | grep -qF '── Sakka の締め ──'; then
  echo "NG: 締め（── Sakka の締め ──）が出ない"
  fail=1
fi
closing="$(printf '%s\n' "${out}" | sed -n '/── Sakka の締め ──/,$p')"
if ! printf '%s\n' "${closing}" | grep -qF '注意: Sakka が書かない場所（state/）が対話のあいだに変わりました'; then
  echo "NG: 締めに「注意: Sakka が書かない場所（state/）が対話のあいだに変わりました」が出ない"
  fail=1
fi
if ! printf '%s\n' "${closing}" | grep -qF 'daihon/state/approvals.json'; then
  echo "NG: 締めに daihon/state/approvals.json が出ない"
  fail=1
fi

exit "${fail}"
