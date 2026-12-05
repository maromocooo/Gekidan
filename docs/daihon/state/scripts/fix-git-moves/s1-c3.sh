#!/usr/bin/env bash
# daihon-check: fix-git-moves/s1-c3
# def-hash: sha256:16e56e87c04c510461416734143845778bc16e95e7597b1a78a5e2954b2da598
# サブモジュール tool を持つ写しで、偽の開発役が tool の中で commit する修正ループを
# --json なしと --json 付きで（別の写しで）回し、締めに tool の HEAD の動きが出ること、
# git_moves に tool の要素がちょうど 1 つあり head_before と head_after が違うことを確かめる。

ROOT="$(pwd)"

KANTOKU=""
if command -v kantoku >/dev/null 2>&1; then
  KANTOKU="$(command -v kantoku)"
elif [ -x "${HOME}/Gekidan/.tools/bin/kantoku" ]; then
  KANTOKU="${HOME}/Gekidan/.tools/bin/kantoku"
elif [ -x "${ROOT}/Kantoku/target/release/kantoku" ]; then
  KANTOKU="${ROOT}/Kantoku/target/release/kantoku"
else
  echo "kantoku の実行ファイルが見つからない" >&2
  exit 77
fi
for t in git jq; do
  if ! command -v "${t}" >/dev/null 2>&1; then
    echo "${t} が見つからない" >&2
    exit 77
  fi
done
if [ ! -d "${ROOT}/Daihon/examples/v2" ] || [ ! -d "${ROOT}/Daihon/examples/sample-project" ]; then
  echo "Daihon/examples の見本が見つからない" >&2
  exit 77
fi

D="$(mktemp -d)"
trap 'rm -rf "${D}"' EXIT
S="${D}/sub"

# サブモジュールの元になるリポジトリ
if ! (mkdir -p "${S}" && cd "${S}" && echo tool > README.md && git init -q && git add -A &&
  git -c user.name=t -c user.email=t@example.invalid commit -qm sub); then
  echo "サブモジュールの元の準備に失敗した" >&2
  exit 1
fi

cat >"${D}/worker.sh" <<'EOF'
git -C tool -c user.name=t -c user.email=t@example.invalid commit -q --allow-empty -m x
touch fixed.txt
EOF

prepare() {
  local w="$1"
  cp -R "${ROOT}/Daihon/examples/v2" "${w}" &&
    (cd "${w}" && git init -q &&
      git -c protocol.file.allow=always submodule add -q "${S}" tool &&
      git add -A &&
      git -c user.name=t -c user.email=t@example.invalid commit -qm base)
}

run_fix() {
  local w="$1"
  shift
  (cd "${w}" && SAMPLE_CLI_FULL=1 PATH="${ROOT}/Daihon/examples/sample-project:${PATH}" \
    "${KANTOKU}" fix --scenario session-handoff --yes --no-model --max-retries 1 \
    --worker "cmd:sh ${D}/worker.sh" "$@")
}

fail=0

# 1 回目: --json なし（終了コードは期待にないので見ない）
if ! prepare "${D}/w"; then
  echo "準備（1 つめの写し）に失敗した" >&2
  exit 1
fi
code=0
run_fix "${D}/w" >"${D}/out.txt" 2>"${D}/err.txt" || code=$?
echo "情報: --json なしの終了コード ${code}"
last="$(grep -v '^[[:space:]]*$' "${D}/out.txt" | tail -n 1)"
case "${last}" in
  "判定:"*) echo "OK: 最後の空でない行: ${last}" ;;
  *)
    echo "NG: 最後の空でない行が「判定:」で始まらない: ${last}" >&2
    fail=1
    ;;
esac
lastno="$(grep -n -v '^[[:space:]]*$' "${D}/out.txt" | tail -n 1 | cut -d: -f1)"
before=""
if [ -n "${lastno}" ] && [ "${lastno}" -gt 1 ]; then
  before="$(head -n "$((lastno - 1))" "${D}/out.txt" | grep -F 'tool' | grep -F 'HEAD' || true)"
fi
if [ -n "${before}" ]; then
  echo "OK: 判定の行より前に tool と HEAD を含む行がある: ${before}"
else
  echo "NG: 判定の行より前に tool と HEAD をどちらも含む行がない" >&2
  fail=1
fi

# 2 回目: 別の写しで --json 付き
if ! prepare "${D}/w2"; then
  echo "準備（2 つめの写し）に失敗した" >&2
  exit 1
fi
code=0
run_fix "${D}/w2" --json >"${D}/out.json" 2>"${D}/err2.txt" || code=$?
echo "情報: --json 付きの終了コード ${code}"
if ! jq -e . "${D}/out.json" >/dev/null 2>&1; then
  echo "NG: --json の出力が JSON として読めない" >&2
  fail=1
else
  n="$(jq '[(.git_moves // [])[] | select(.repo == "tool")] | length' "${D}/out.json" 2>/dev/null || echo x)"
  if [ "${n}" = "1" ]; then
    echo "OK: git_moves のうち repo が tool の要素がちょうど 1 つ"
    hb="$(jq -r '[(.git_moves // [])[] | select(.repo == "tool")][0].head_before // ""' "${D}/out.json")"
    ha="$(jq -r '[(.git_moves // [])[] | select(.repo == "tool")][0].head_after // ""' "${D}/out.json")"
    if printf '%s' "${hb}" | grep -Eq '^[0-9a-fA-F]{40}$'; then
      echo "OK: head_before が 40 桁の 16 進数: ${hb}"
    else
      echo "NG: head_before が 40 桁の 16 進数ではない: ${hb}" >&2
      fail=1
    fi
    if printf '%s' "${ha}" | grep -Eq '^[0-9a-fA-F]{40}$'; then
      echo "OK: head_after が 40 桁の 16 進数: ${ha}"
    else
      echo "NG: head_after が 40 桁の 16 進数ではない: ${ha}" >&2
      fail=1
    fi
    if [ -n "${hb}" ] && [ "${hb}" != "${ha}" ]; then
      echo "OK: head_before と head_after が違う"
    else
      echo "NG: head_before と head_after が同じ（または空）" >&2
      fail=1
    fi
  else
    echo "NG: git_moves のうち repo が tool の要素が ${n} 個（ちょうど 1 つではない）: $(jq -c '.git_moves // "（git_moves が無い）"' "${D}/out.json")" >&2
    fail=1
  fi
fi

exit "${fail}"
