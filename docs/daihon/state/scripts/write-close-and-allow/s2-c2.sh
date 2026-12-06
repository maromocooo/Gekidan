#!/usr/bin/env bash
# daihon-check: write-close-and-allow/s2-c2
# def-hash: sha256:4b8d2096795f4eee494f3160c0a28a4f4bc8df5381c9484684865f386a09fbfe
# 人が別の端末で記録したあと（裏のシェルの daihon check）に、同じファイルをほかが書き換えたら、
# 人の記録とみなされず、注意の一覧（半角空白 2 つで始まる行）に done-notify.json が出る。
set -u

# 目印（DAIHON_AGENT）があるときは、外さずに何も変えないまま終わる
if [ -n "${DAIHON_AGENT:-}" ]; then
  echo "DAIHON_AGENT が空でないので、この環境では確かめられない"
  exit 77
fi

ROOT="$(pwd)"
BIN="${ROOT}/.tools/bin"
for t in daihon sakka; do
  if [ ! -x "${BIN}/${t}" ]; then
    echo "${t} の実行ファイルが .tools/bin に無いので、この環境では確かめられない"
    exit 77
  fi
done
if ! command -v git >/dev/null 2>&1; then
  echo "git が無いので、この環境では確かめられない"
  exit 77
fi
if [ ! -d "${ROOT}/Daihon/examples/v2" ]; then
  echo "NG: Daihon/examples/v2 が無い"
  exit 1
fi

d="$(mktemp -d)"
BG=""
cleanup() {
  if [ -n "${BG}" ]; then
    kill "${BG}" 2>/dev/null
    wait "${BG}" 2>/dev/null
  fi
  rm -rf "${d}"
}
trap cleanup EXIT

W="${d}/try-write-after-human"
mkdir -p "${W}" && cp -R "${ROOT}/Daihon/examples/v2" "${W}/app" && cd "${W}/app" \
  && git init -q && git add -A \
  && git -c user.name=sakka-test -c user.email=sakka-test@example.invalid commit -qm base
if [ $? -ne 0 ]; then
  echo "NG: 試験用の写しの準備に失敗した"
  exit 1
fi

# 人が別の端末で記録する代わりの、目印の無い裏のシェル（daihon check だけを打つ）
(
  i=0
  while [ ! -e "${W}/go" ] && [ "${i}" -lt 300 ]; do sleep 0.2; i=$((i+1)); done
  if [ -e "${W}/go" ]; then
    cd "${W}/app" \
      && PATH="${BIN}:${PATH}" daihon check done-notify s2-c2 --pass --device test-display
    echo $? > "${W}/done"
  fi
) > "${W}/bg.txt" 2>&1 &
BG=$!

# 偽の Sakka: 合図を置いて裏のシェルが済むのを待ち、そのあと同じ done-notify.json を書き換える
SAKKA_AGENT_CMD="sh -c 'touch ${W}/go; i=0; until [ -e ${W}/done ] || [ \$i -ge 300 ]; do sleep 0.2; i=\$((i+1)); done; echo >> daihon/state/scenarios/done-notify.json'" \
  PATH="${BIN}:${PATH}" sakka write --root . --no-commit > "${W}/out4.txt" 2>&1
code=$?

wait "${BG}" 2>/dev/null
BG=""

OUT="${W}/out4.txt"
WARN='注意: Sakka が書かない場所（state/）'
ok=1

done_v="$(cat "${W}/done" 2>/dev/null | tr -d '[:space:]')"
if [ "${done_v}" != "0" ]; then
  echo "NG: done の中身が 0 でない（${done_v:-無し}）: $(tr '\n' ' ' < "${W}/bg.txt" 2>/dev/null)"
  ok=0
fi
if [ "${code}" != "0" ]; then
  echo "NG: sakka write の終了コードが 0 でない（${code}）"
  ok=0
fi

if ! grep -qF -- "${WARN}" "${OUT}"; then
  echo "NG: out4.txt に「注意: Sakka が書かない場所（state/）」の行が無い"
  ok=0
else
  # 注意の行のすぐ後に続く、半角空白 2 つで始まる行（連続するもの）を集める
  block="$(awk -v warn="${WARN}" '
    found == 1 { if (substr($0, 1, 2) == "  ") { print; next } else { exit } }
    index($0, warn) > 0 { found = 1 }
  ' "${OUT}")"
  if ! printf '%s\n' "${block}" | grep -qF 'daihon/state/scenarios/done-notify.json'; then
    echo "NG: 注意の行のすぐ後に続く半角空白 2 つで始まる行に daihon/state/scenarios/done-notify.json が無い"
    ok=0
  fi
fi

if [ "${ok}" -ne 1 ]; then
  echo "--- out4.txt"
  cat "${OUT}"
  exit 1
fi
echo "OK: 人の記録のあとに書き換えられた done-notify.json が、注意の一覧に出た"
exit 0
