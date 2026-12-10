#!/usr/bin/env bash
# daihon-check: ci-record-pin/s2-c1
# def-hash: sha256:fa6e5ec31afada373ba6c0ea4fd9c8391b454146bad678d42f806d4aa523f6f2
# CI の記録（by: ci の先行調査の結果と CI の run の記録）のある台本を、kantoku spike list と sakka prompt が読めることを確かめる。

if [ -n "${GEKIDAN_INSIDE_RUN:-}" ]; then
  echo "GEKIDAN_INSIDE_RUN が付いているので、この環境では確かめられない" >&2
  exit 77
fi
if ! command -v jq >/dev/null 2>&1; then
  echo "jq が無いので、この環境では確かめられない" >&2
  exit 77
fi

ROOT="$(pwd)"
D="$(mktemp -d)"
trap 'rm -rf "${D}"' EXIT

# 準備 C（ci-result-record）
cp -R "${ROOT}/Daihon/examples/v2" "${D}/app" && cd "${D}/app" && git init -q && git add -A \
  && git -c user.name=t -c user.email=t@example.invalid commit -qm base || { echo "NG: 準備 C に失敗した"; exit 1; }
export PATH="${ROOT}/.tools/bin:${PATH}"

fail=0
ng() { echo "NG: $*"; fail=1; }

# ci-result-record の s2-c1 の notify-permission のコマンド
DAIHON_AGENT=ci-test daihon check spike notify-permission --go --reason "CI の run で確かめた" \
  --ci-run https://github.com/example/sample-cli/actions/runs/1001 \
  --commit 0123456789abcdef0123456789abcdef01234567 --tests 96,0 > "${D}/rec1.txt" 2>&1
echo "rec1=$?"
# ci-result-record の s1-c1 の 1 つめの記録のコマンド
DAIHON_AGENT=ci-test daihon ci record --run https://github.com/example/sample-cli/actions/runs/1001 \
  --workflow ci.yml --commit 0123456789abcdef0123456789abcdef01234567 --conclusion success --tests 96,0 > "${D}/rec2.txt" 2>&1
echo "rec2=$?"

kantoku spike list --root . --json > "${D}/spikes.json"; k=$?; echo "k=${k}"
sakka prompt --root . > "${D}/prompt.txt"; s=$?; echo "s=${s}"

# kantoku spike list
[ "${k}" -eq 0 ] || ng "kantoku spike list の終了コードが ${k}"
res="$(jq -r '[.. | objects | select(.id? == "notify-permission" and ((.status? // .result?) != null))][0] | (.status // .result // "なし")' "${D}/spikes.json" 2>/dev/null)"
if [ "${res}" != "go" ]; then
  ng "spikes.json の notify-permission の結果が可（go）でなく「${res}」"
fi

# sakka prompt
[ "${s}" -eq 0 ] || ng "sakka prompt の終了コードが ${s}"
# 「許可」「不可」の中の字は結果の「可」に数えない（問いの文に「許可」がある）
if ! grep -F 'spike:notify-permission' "${D}/prompt.txt" | sed -e 's/許可//g' -e 's/不可//g' | grep -qF '可'; then
  ng "prompt.txt の spike:notify-permission を含む行に「可」が無い: $(grep -F -m1 'spike:notify-permission' "${D}/prompt.txt")"
fi

# 今の台本の要約の章（「# 3. 今の台本」の行から「# 4. 形式の仕様」で始まる行の手前まで）
awk 'index($0, "# 3. 今の台本") == 1 { on = 1 } index($0, "# 4. 形式の仕様") == 1 { on = 0 } on { print }' \
  "${D}/prompt.txt" > "${D}/section3.txt"
if [ ! -s "${D}/section3.txt" ]; then
  ng "prompt.txt に「# 3. 今の台本」の章が見つからない"
fi

# 形式のエラー・警告の目印が無い
for f in spikes.json section3.txt; do
  for code in V2-STATE-RECORD V2-LAYOUT-UNKNOWN; do
    if grep -qF "${code}" "${D}/${f}"; then
      ng "${f} に ${code} がある: $(grep -F -m1 "${code}" "${D}/${f}" | cut -c1-200)"
    fi
  done
done

exit "${fail}"
