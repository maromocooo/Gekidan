#!/usr/bin/env bash
# daihon-check: originals-one-place/s2-c1
# def-hash: sha256:e0cdb6c6a8c4d6c1d75930ac9728b69a9c0a0e48db573ab531937a2594d0ce4b
# 原本の場所 testbed/（下のフォルダとファイルへのリンクを含む）で kantoku watch のあと、
# session-start の s1-c1・s1-c2 が通り、daihon status で検証待ちに出ず、
# s1-c1 の evidence.originals の形（dirs と files、値は sha256: と中身の SHA-256）が今までどおりかを確かめる。
set -u
export PATH="${HOME}/Gekidan/.tools/bin:${HOME}/.cargo/bin:${PATH}"
root="$(pwd)"
examples="${root}/Daihon/examples"
[ -d "${examples}/v2" ] || examples="${HOME}/Gekidan/Daihon/examples"
if [ ! -d "${examples}/v2" ] || [ ! -f "${examples}/sample-project/sample-cli" ]; then
  echo "見本（Daihon/examples）が見つからない"; exit 77
fi
for t in kantoku daihon git jq; do
  command -v "${t}" >/dev/null 2>&1 || { echo "${t} が見つからない"; exit 77; }
done
if command -v shasum >/dev/null 2>&1; then
  sha() { shasum -a 256 "$1" | awk '{print $1}'; }
elif command -v sha256sum >/dev/null 2>&1; then
  sha() { sha256sum "$1" | awk '{print $1}'; }
else
  echo "SHA-256 を計算する道具が見つからない"; exit 77
fi

d="$(mktemp -d)"; trap 'rm -rf "${d}"' EXIT
w="${d}/try-originals-one"
cp -R "${examples}/v2" "${w}" || { echo "NG: 見本を写せない"; exit 1; }
cd "${w}" || exit 1
mkdir -p testbed/sub \
  && cp "${examples}/sample-project/sample-cli" testbed/ \
  && echo メモ > testbed/sub/notes.txt \
  && ln -s sample-cli testbed/link \
  || { echo "NG: 試験台を作れない"; exit 1; }
printf '{ "original_dirs": ["testbed"] }\n' > .kantoku-guard.json
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.invalid GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.invalid
git init -q && git add -A && git commit -qm base || { echo "NG: git の準備に失敗"; exit 1; }

watch_out="$(PATH="${PWD}/testbed:${PATH}" kantoku watch --once --force --no-model --scenario session-start 2>&1)"
echo "${watch_out}"
status_out="$(daihon status 2>&1)"
echo "${status_out}"

ok=0
for c in s1-c1 s1-c2; do
  if ! printf '%s\n' "${watch_out}" | grep -q "session-start/${c}: 通った"; then
    echo "NG: kantoku watch で session-start/${c} が通ったと出ない"; ok=1
  fi
done

block="$(printf '%s\n' "${status_out}" | awk '
  /^  \[[^]]*\] / { inb = ($2 == "session-start") }
  /^[^ ]/ { inb = 0 }
  inb { print }')"
if [ -z "${block}" ]; then
  echo "NG: daihon status に session-start が出ない"; ok=1
fi
pending="$(printf '%s\n' "${block}" | grep '検証待ち' || true)"
for c in s1-c1 s1-c2; do
  if printf '%s\n' "${pending}" | grep -q -- "${c}"; then
    echo "NG: daihon status で session-start の検証待ちに ${c} が出る"; ok=1
  fi
done

state="daihon/state/scenarios/session-start.json"
if [ ! -f "${state}" ]; then
  echo "NG: ${state} が無い"; exit 1
fi
orig="$(jq -c '.checks["s1-c1"].result.evidence.originals // empty' "${state}" 2>/dev/null)"
echo "evidence.originals: ${orig}"
if [ -z "${orig}" ]; then
  echo "NG: s1-c1 の記録に evidence.originals が無い"; exit 1
fi

dirs="$(printf '%s' "${orig}" | jq -c '.dirs')"
if [ "${dirs}" != '["testbed"]' ]; then
  echo "NG: evidence.originals の dirs が testbed の 1 つだけではない（${dirs}）"; ok=1
fi

keys="$(printf '%s' "${orig}" | jq -r '(.files // {}) | keys | sort | join(",")')"
if [ "${keys}" != "testbed/link,testbed/sample-cli,testbed/sub/notes.txt" ]; then
  echo "NG: evidence.originals の files のキーがちょうど 3 つ（testbed/link・testbed/sample-cli・testbed/sub/notes.txt）ではない（${keys}）"; ok=1
fi

check_val() {
  key="$1"; target="$2"
  got="$(printf '%s' "${orig}" | jq -r --arg k "${key}" '.files[$k] // ""')"
  want="sha256:$(sha "${target}" | tr 'A-F' 'a-f')"
  if ! printf '%s\n' "${got}" | grep -qE '^sha256:[0-9a-f]{64}$'; then
    echo "NG: files の ${key} の値が sha256: と小文字 16 進 64 桁の形ではない（${got}）"; ok=1
  elif [ "${got}" != "${want}" ]; then
    echo "NG: files の ${key} の値が ${target} の中身の SHA-256 と違う（記録=${got} / 実際=${want}）"; ok=1
  fi
}
check_val "testbed/link" "testbed/sample-cli"
check_val "testbed/sample-cli" "testbed/sample-cli"
check_val "testbed/sub/notes.txt" "testbed/sub/notes.txt"

exit "${ok}"
