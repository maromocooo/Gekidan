#!/usr/bin/env bash
# daihon-check: view-change-summary/s2-c2
# def-hash: sha256:7bfd719eb21604a991773783d1c7b8241fa6b4950e2cc110e8de3a19a93c1067
# daihon spec のシナリオの詳細の章（15）と Sakka のスキルに、`## 変更の要約` の決まりがあるかを確かめる
set -u
export PATH="${HOME}/Gekidan/.tools/bin:${HOME}/.cargo/bin:${PATH}"

command -v daihon >/dev/null 2>&1 || { echo "daihon が見つからない"; exit 77; }
skill="${HOME}/Gekidan/Sakka/skills/sakka/SKILL.md"
[ -f "${skill}" ] || { echo "Sakka のスキルが見つからない: ${skill}"; exit 77; }

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

daihon spec > "${d}/spec.txt" 2>&1 || { echo "daihon spec が失敗した"; exit 1; }

# シナリオの詳細の章（## 15. から ## 16. の手前まで）
awk '/^## 15\./{f=1} /^## 16\./{f=0} f' "${d}/spec.txt" > "${d}/ch15.txt"
grep -q 'シナリオの詳細' "${d}/ch15.txt" || { echo "仕様にシナリオの詳細の章が見つからない"; exit 1; }

fail=0
need() { # $1=ファイル $2=説明 $3...=どれかが含まれればよい（ERE）
  f="$1"; desc="$2"; shift 2
  for pat in "$@"; do
    if grep -Eq -- "${pat}" "${f}"; then echo "OK: ${desc}"; return 0; fi
  done
  echo "NG: ${desc}"; fail=1
}

c="${d}/ch15.txt"
need "${c}" "仕様: 見出し ## 変更の要約" '^## 変更の要約'
need "${c}" "仕様: 行の書き方 - <YYYY-MM-DD>: <何が変わったか>" '- <YYYY-MM-DD>: <何が変わったか>'
need "${c}" "仕様: 定義のハッシュに入らない" '定義のハッシュ[^。]*入らない'
need "${c}" "仕様: 前回見たときからの変更に、比べる相手のあとに足された行を出す" '前回見たときからの変更[^。]*比べる相手のあとに足された行'

s="${skill}"
need "${s}" "スキル: 要件やチェックを変えたら ## 変更の要約 に 1 行足す" '要件やチェックを変えたら[^。]*変更の要約[^。]*1 行足す'
need "${s}" "スキル: 1 行は 60 字くらいまで" '60 ?字くらい'
need "${s}" "スキル: チェックの ID を書かない" 'チェックの ID[^。]*書かない'
need "${s}" "スキル: オーナーが読んで分かる言葉で書く" 'オーナーが読んで分かる言葉で'

# スキルの 3 つの書き方の決まりが「変更の要約」の決まりのそばにあること（同じ箇所の決まりとして）
awk '/変更の要約/{n=NR} n && NR<=n+8' "${s}" > "${d}/skill-near.txt"
need "${d}/skill-near.txt" "スキル: 60 字の決まりが変更の要約の決まりのそばにある" '60 ?字くらい'
need "${d}/skill-near.txt" "スキル: ID を書かない決まりが変更の要約の決まりのそばにある" 'チェックの ID[^。]*書かない'
need "${d}/skill-near.txt" "スキル: オーナーの言葉の決まりが変更の要約の決まりのそばにある" 'オーナーが読んで分かる言葉で'

exit "${fail}"
