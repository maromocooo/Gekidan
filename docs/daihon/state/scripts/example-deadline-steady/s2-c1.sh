#!/usr/bin/env bash
# daihon-check: example-deadline-steady/s2-c1
# def-hash: sha256:97dec16f3e02151db025b463b8651c6e9b06c61862a3d215cdbdf0aa350c5ab4
# 期限を 2020-01-01 にした見本の写しで、spike list が期限切れを出し、spike run がモデルを呼ばずに 5 で断る
set -u
export PATH="${HOME}/Gekidan/.tools/bin:${HOME}/.cargo/bin:${PATH}"

src="${PWD}/Daihon/examples/v2"
for t in kantoku git sed; do
  if ! command -v "${t}" >/dev/null 2>&1; then
    echo "${t} が見つからないので実行できない" >&2; exit 77
  fi
done
if [ ! -d "${src}" ]; then
  echo "見本 Daihon/examples/v2 が見つからないので実行できない" >&2; exit 77
fi
kbin="$(command -v kantoku)"

if [ -d "${HOME}/Gekidan/.tmp" ]; then
  T="$(mktemp -d "${HOME}/Gekidan/.tmp/verify-deadline-s2c1.XXXXXX")"
else
  T="$(mktemp -d)"
fi
trap 'rm -rf "${T}"' EXIT

# モデルを呼んだかを見るため、エージェントの CLI の名前で、呼ばれたら印を残すだけの偽物を先頭に置く
mkdir -p "${T}/fakebin"
for a in claude codex agy; do
  cat > "${T}/fakebin/${a}" <<EOF
#!/bin/sh
echo "${a} \$*" >> "${T}/model-called.txt"
exit 1
EOF
  chmod +x "${T}/fakebin/${a}"
done
export PATH="${T}/fakebin:${PATH}"

cp -R "${src}/." "${T}/w" || { echo "NG: 見本を写せない"; exit 1; }
cd "${T}/w" || { echo "NG: 写した先に移れない"; exit 1; }
sed 's/^deadline: .*/deadline: 2020-01-01/' daihon/spikes/global-hotkey.md > g.tmp \
  && mv g.tmp daihon/spikes/global-hotkey.md \
  || { echo "NG: 写しの global-hotkey.md の期限を書き換えられない"; exit 1; }
git init -q && git add -A \
  && git -c user.name=t -c user.email=t@example.invalid commit -qm base \
  || { echo "NG: 写しの git の準備に失敗した"; exit 1; }

list_out="$("${kbin}" spike list --root . 2>&1)"
printf '%s\n' "${list_out}"

run_out="$("${kbin}" spike run global-hotkey --root . 2>&1)"
run_code=$?
printf '%s\n' "${run_out}"
echo "run=${run_code}"

ng=0
if ! printf '%s\n' "${list_out}" | grep -F 'global-hotkey' | grep -qF '期限切れ'; then
  echo "NG: kantoku spike list の global-hotkey の行に 期限切れ が無い"; ng=1
fi
if [ "${run_code}" -ne 5 ]; then
  echo "NG: kantoku spike run の終了コードが ${run_code} で 5 ではない"; ng=1
fi
if [ -e "${T}/model-called.txt" ]; then
  echo "NG: kantoku spike run がモデルの CLI を呼んだ: $(head -n 1 "${T}/model-called.txt")"; ng=1
fi
if ! printf '%s\n' "${run_out}" | grep -qF '2020-01-01'; then
  echo "NG: kantoku spike run の出力に 2020-01-01 が無い"; ng=1
fi
if ! printf '%s\n' "${run_out}" | grep -qF '過ぎて未決'; then
  echo "NG: kantoku spike run の出力に 過ぎて未決 が無い"; ng=1
fi
if [ -e daihon/state/spikes/global-hotkey.json ]; then
  echo "NG: 写しに daihon/state/spikes/global-hotkey.json ができている"; ng=1
fi
exit "${ng}"
