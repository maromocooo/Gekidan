#!/usr/bin/env bash
# 見本の台本（Daihon/examples/v2）を、モデルなしで 1 回見張る（README の Quick start）。
#
# - 見本は .quick-start/example/ に写してから見張る（git で無視している作業用のフォルダ）。
#   見本の原本と、clone の中の追跡しているファイルは変えない。
# - 試験台の sample-cli（Daihon/examples/sample-project/sample-cli）を写しの bin/ に置き、PATH に足す。
#   試験台には、わざと作っていない所（handoff と watch）がある。見張りがそこで止まるのを見るのが目的。
# - daihon・kantoku・sakka は scripts/build-tools.sh がビルドしたものを使う（PATH には頼らない）。
# - モデルも鍵も使わない（--no-model）。
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
bin="$("${root}/scripts/tools-dir.sh")"
example="${root}/Daihon/examples/v2"
testbed="${root}/Daihon/examples/sample-project/sample-cli"
work="${root}/.quick-start/example"

[ -x "${bin}/kantoku" ] || {
  echo "${bin}/kantoku がありません。先に scripts/build-tools.sh を打ってください。" >&2
  exit 1
}
[ -d "${example}/daihon" ] && [ -f "${testbed}" ] || {
  echo "見本（Daihon/examples/v2）か試験台（Daihon/examples/sample-project/sample-cli）が見つかりません。" >&2
  exit 1
}
command -v python3 >/dev/null 2>&1 || {
  echo "試験台の sample-cli は python3 で動きます。python3 を入れてから、もう一度打ってください。" >&2
  exit 1
}

# 前の写しを消して、見本と試験台を写す（毎回まっさらな見本から始める）
rm -rf "${work}" "${root}/.quick-start/view.html" # 前の写しのページも消す（scripts/view-example.sh で作り直す）
mkdir -p "${work}/bin"
cp -Rp "${example}/." "${work}/"
cp -p "${testbed}" "${work}/bin/sample-cli"
chmod +x "${work}/bin/sample-cli"

# 写しを、それだけの git リポジトリにする（Kantoku は git で変化を見る。clone の git には混ぜない）
(
  cd "${work}"
  git init -q
  git add -A
  git -c user.name=quick-start -c user.email=quick-start@example.invalid -c commit.gpgsign=false \
    commit -qm "見本の写し"
)

echo "==> 見本の写し: ${work#"${root}/"}"
echo "==> モデルなしで 1 回見張ります（依存が満たされていないシナリオも確かめる）"
# 見張りの出力を写しの外に控える（「スクリプトの作り直しが要る」は記録に残らないので、出力から拾う）
log="$(mktemp "${TMPDIR:-/tmp}/watch-example.XXXXXX")"
trap 'rm -f "${log}"' EXIT
rc=0
(
  cd "${work}"
  # Kantoku・Daihon の中から渡される目印は外す（初めての人の手元と同じにする）
  for v in $(env | sed -n 's/^\(KANTOKU_[A-Za-z0-9_]*\)=.*/\1/p; s/^\(DAIHON_[A-Za-z0-9_]*\)=.*/\1/p'); do
    unset "${v}"
  done
  PATH="${bin}:${work}/bin:${PATH}" "${bin}/kantoku" watch --root . --once --no-model --ignore-dependencies
) 2>&1 | tee "${log}" || rc=$?

# 「スクリプトの作り直しが要る」と出たチェック（定義が変わって、古い再実行用スクリプトを使わなかったもの）
stale="$(
  sed -n 's/^[[:space:]│]*\([A-Za-z0-9_.-]*\/[A-Za-z0-9_.-]*\): スクリプトの作り直しが要る.*/\1/p' "${log}" \
    | awk '!seen[$0]++ { out = out (out == "" ? "" : "・") $0 } END { if (out != "") print out }'
)"
stale_note() {
  [ -n "${stale}" ] || return 0
  echo "    ${stale}: 「スクリプトの作り直しが要る」と出たのも見本の一部です（チェックの定義を変えたあとの見え方を見せるため、わざと古い再実行用スクリプトを置いています）。"
}

# 見張りの記録（daihon/state/scenarios/*.json）から、この見張りで再実行用スクリプトが落ちたチェックを出す
stopped="$(
  cd "${work}"
  python3 - <<'PY'
import json, pathlib
for p in sorted(pathlib.Path("daihon/state/scenarios").glob("*.json")):
    data = json.loads(p.read_text(encoding="utf-8"))
    for cid, c in (data.get("checks") or {}).items():
        r = c.get("result") or {}
        if r.get("state") == "failed" and r.get("by") == "script":
            print(f"{p.stem}/{cid}")
PY
)"

echo
if [ -n "${stopped}" ]; then
  echo "==> 見張りが止まったチェック:"
  printf '%s\n' "${stopped}" | sed 's/^/      /'
  echo "    ここは見本の試験台（sample-cli）でわざと作っていない所（handoff と watch）です。未完成の所で止まれば成功です。"
  stale_note
else
  echo "==> 落ちたチェックはありませんでした（見本の試験台には、わざと作っていない所があるはずです）。"
  stale_note
fi
echo "    見張りが出した「次に打つコマンド」は自分のプロジェクトで使うときの形です（README の『自分のプロジェクトで使い始める』）。見本では打たなくてかまいません。"
echo "    記録は ${work#"${root}/"}/daihon/state/ にあります（見本の原本は変わっていません）。"
echo "    見本の台本のページは scripts/view-example.sh で見られます（.quick-start/ の下に 1 枚の HTML を書き出します。ボタンで記録するページは --serve）。"
exit "${rc}"
