#!/usr/bin/env bash
# daihon-check: dev-everywhere/s1-c2
# def-hash: sha256:830e9e3ee1673b5956eebab4d63b658e0bb0a9557fae5f780cb48f3b634122db
# リポジトリのルートで .gitmodules の branch の設定を読み、
# ちょうど 3 行で、Daihon・Kantoku・Sakka の branch がどれも dev かを確かめる。

if ! command -v git >/dev/null 2>&1; then
  echo "git が見つからない"
  exit 77
fi

if [ ! -f .gitmodules ]; then
  echo "NG: リポジトリのルートに .gitmodules が無い"
  exit 1
fi

out="$(git config -f .gitmodules --get-regexp '^submodule\..*\.branch$')"
code=$?
if [ "${code}" -ne 0 ] && [ "${code}" -ne 1 ]; then
  echo "NG: git config が終了コード ${code} で終わった"
  exit 1
fi

printf '%s\n' "${out}"

if [ -z "${out}" ]; then
  lines=0
else
  lines="$(printf '%s\n' "${out}" | wc -l | tr -d ' ')"
fi

if [ "${lines}" -ne 3 ]; then
  echo "NG: 出た行が 3 行ではなく ${lines} 行"
  exit 1
fi

fail=0
for name in Daihon Kantoku Sakka; do
  key="submodule.${name}.branch"
  val="$(printf '%s\n' "${out}" | awk -v k="${key}" '$1 == k { $1 = ""; sub(/^ /, ""); print; exit }')"
  if [ -z "${val}" ]; then
    echo "NG: ${key} の行が出ない"
    fail=1
  elif [ "${val}" != "dev" ]; then
    echo "NG: ${key} の値が dev ではなく ${val}"
    fail=1
  fi
done

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
exit 0
