---
id: stuck-cause-repeat
---

## 概要
詰まりの原因は、同じ種類がくり返し出ることがある（置く前の検査の当たりすぎ、見本やテストが日付に頼っている、など）。1 回ずつ見ていると、同じ直しを何度も頼んだり、道具の側の根を直さずに台本の側で避け続けたりしやすい。
オーナーの言葉（12/9。要点）「仕分けつきで記録を残し、同じ種類が続いたら分かるように出す。」オーナーの答え（12/10）「質問 8 つは、全部お勧めのとおりでかまいません。」（質問 7 のお勧め: 同じ細かい種類が 2 回め以上なら、カードに 1 行出す）
この行では、調べ役の仕分けが付いた詰まりのカードを数え、同じ細かい種類が 2 回め以上ならカードにそのことを 1 行出し、原因ごとの数を一覧で見られるようにする。数えるのは台本に残る発見なので、別の機械でも同じになる。

## 要件
- r1: デーモンが調べ役の結果つきで詰まりの発見を置くとき（daemon-investigate の r5。`kantoku_investigation.status` が `ok`）、同じプロジェクトの `state/findings/` の、`kantoku_investigation.status` が `ok` で `kantoku_investigation.kind` が同じ発見（仕分け済みのものも含む）を数える。種類の名前は、前後の空白を除き、英字の大文字と小文字を区別しないで比べる
- r2: r1 で前の発見が 1 つ以上あれば、置く発見の詳しい説明に `同じ種類が <n> 回め（前の発見: <id>, …）` の 1 行が入る（`<n>` は前の発見の数に 1 を足したもの。id は古い順）。発見の `kantoku_investigation` に `repeat`（`<n>`）が入る。前の発見が無ければ、この 1 行も `repeat` も無い
- r3: `kantoku investigate <シナリオ>`（investigate-command）の結果が `ok` のときも、r1 と同じ数え方で前の発見が 1 つ以上あれば、人が読む形の出力に `これまでのカードで同じ種類: <数> 件（<id>, …）` の 1 行が出て、`--json` に `repeat`（前の発見の数に 1 を足したもの）が入る
- r4: `kantoku investigate --counts`（`--root` を付けなければ今いるフォルダが対象）は、そのプロジェクトの `kantoku_investigation.status` が `ok` の発見を数え、原因（道具の側・台本の側・製品の側・環境）ごとの数と、細かい種類ごとの数・原因・発見の id を、数の多い順に出す。`--json` では `causes`（`tool`・`script`・`product`・`environment` をキーにした数。0 も出す）と `kinds`（`kind`・`cause`・`count`・`findings` の並び）を出す。調べ役は呼ばず、1 日の上限にも数えない
- r5: Kantoku の README（英語と日本語）の `kantoku investigate` の節に、`--counts` と、同じ種類が 2 回め以上ならカードに 1 行出ることが書いてある。英語の README にはひらがなとカタカナを書かない

## ステップ

### Step 1: 同じ種類が 2 回めならカードに出る
- [auto] s1-c1: リポジトリのルートで daemon-investigate の s1-c2 と同じ準備をし（偽の調べ役の `ok` の JSON は `cause` を `tool`、`kind` を ` Lint-Overmatch ` にする）、commit の前に、前の詰まりのカードに見立てて `$T/w/daihon/state/findings/f-20261201-session-start-1.json` を `{"daihon":2,"id":"f-20261201-session-start-1","at":"2026-12-01T09:00:00+09:00","from":"watcher","kind":"stuck","scenario":"session-start","summary":"前の詰まり","kantoku_investigation":{"status":"ok","cause":"tool","kind":"lint-overmatch","file":".kantoku/investigations/x.json"}}` で置き、同じ形で id と `kind` だけを変えた `f-20261201-session-start-2.json`（`kind` が `check-wording`、`cause` が `script`）も置く。daemon-investigate の s1-c2 と同じ `kantoku auto-fix --enable` と `kantoku daemon start` を実行し、`session-handoff` の `stopped` が `true` になるまで（最大 90 秒）待って、デーモンを止める → `kind` が `stuck` で `scenario` が `session-handoff` の発見がちょうど 1 つあり、`.detail` に `同じ種類が 2 回め` と `f-20261201-session-start-1` があって、`f-20261201-session-start-2` が無い。`.kantoku_investigation.repeat` が `2`
  - covers: r1, r2
  - title: 前のカードと同じ細かい種類なら、「同じ種類が 2 回め」と前のカードの id が出る
- [auto] s1-c2: リポジトリのルートで、s1-c1 と同じ準備をし、前のカードに見立てた 2 つの発見を置かない（commit の前に何も足さない）。s1-c1 と同じ流れで `session-handoff` が止まるまで待って、デーモンを止める → `kind` が `stuck` で `scenario` が `session-handoff` の発見の `.detail` に `同じ種類` が無く、`.kantoku_investigation` に `repeat` が無い
  - covers: r2
  - title: 前に同じ種類のカードが無ければ、その 1 行は出ない

### Step 2: 手で調べたときと、原因ごとの数
- [auto] s2-c1: リポジトリのルートで investigate-command の s1-c1 の準備 I をし、commit の前に、s1-c1 と同じ 2 つの発見を `$T/w/daihon/state/findings/` に置く。`KANTOKU_INVESTIGATOR="cmd:sh $T/inv.sh" kantoku investigate session-handoff > "$T/out.txt" 2>&1` と、同じ打ち方に `--json` を付けて `> "$T/out.json"` で実行する（偽の調べ役の `kind` は `lint-overmatch`） → `$T/out.txt` に `これまでのカードで同じ種類: 1 件` と `f-20261201-session-start-1` がある。`jq .repeat "$T/out.json"` が `2`
  - covers: r3
  - title: 手で調べたときも、前のカードと同じ種類ならそう出る
- [auto] s2-c2: リポジトリのルートで investigate-command の s1-c1 の準備 I をし、commit の前に、s1-c1 と同じ 2 つの発見と、同じ形で `kind` が `lint-overmatch`・`cause` が `tool` の `f-20261202-session-start-3.json` と、`kantoku_investigation` の `status` が `timeout` の `f-20261202-session-start-4.json` を置く。`kantoku investigate --counts > "$T/c.txt"; echo "exit=$?"` と `kantoku investigate --counts --json > "$T/c.json"` を実行する（偽の調べ役は渡さない） → `exit=0`。`jq .causes.tool "$T/c.json"` が `2`、`.causes.script` が `1`、`.causes.product` と `.causes.environment` が `0`。`jq -r '.kinds[0].kind' "$T/c.json"` が `lint-overmatch` で、`.kinds[0].count` が `2`、`.kinds[0].findings` に `f-20261201-session-start-1` と `f-20261202-session-start-3` がある。`f-20261202-session-start-4` は `$T/c.json` に無い。`$T/c.txt` に `道具の側` と `lint-overmatch` がある。`.kantoku/investigations/` に `.json` のファイルが無い
  - covers: r4
  - title: 原因ごとと細かい種類ごとの数を、調べ役を呼ばずに一覧で見る

### Step 3: README
- [auto] s3-c1: リポジトリのルートで `Kantoku/README.md` と `Kantoku/README.ja.md` を読む → どちらにも `kantoku investigate` を含む節（`## ` か `### ` の見出しの範囲）に `--counts` がある。日本語の節に `同じ種類` がある。英語の節に `same kind`（大文字小文字は問わない）がある。`Kantoku/README.md` のコードブロックの外にひらがなとカタカナが無い
  - covers: r5
  - title: README に、原因の数え方と同じ種類の知らせ方が書いてある

## メモ
- 2026-12-10: とりまとめ役の依頼で詳細を書いた。オーナーの言葉と答えは概要に写した（本人の言葉と答え。質問 7 の中身は、前の回に Sakka が出したお勧めのとおり）。
- **数えるのは発見だけ**（r1。前の回のお勧めのとおり）: 発見は台本の `state/` にあって git に残るので、別の機械でも同じ数になる。実行時の置き場 `.kantoku/investigations/` は数えない（機械ごとに違い、伏せ字にしない材料を含むため）。1 回めの調べ（daemon-investigate の `first_failure`）は知らせに付くだけで発見にならないので数えない。同じ理由で止めたときは、その見立てがカードに入るので、そこで 1 回と数える。
- **細かい種類の名前のそろえ方**（r1。Sakka の判断）: 名前は調べ役が書くので、前後の空白と大文字・小文字だけをそろえる。言い換え（`lint-overmatch` と `abs-path-false-positive` など）を同じとみなすのは、使ってみて要ると分かってから（たとえば頼みの文に、これまでの種類の名前の一覧を渡す）。
- **一覧の置き場**（r4。Sakka の判断）: 新しいコマンドを増やさず `kantoku investigate --counts` にした。プロジェクトをまたぐ数（`gekidan status`）は、前の回のお勧めのとおり使ってみてから。
- 前のカードに見立てた発見は、写しの中の試験の準備として置く（台本の状態の書き手の決まりには当たらない）。発見の形は daemon-investigate の `kantoku_investigation` に合わせた。
- s1-c1 の偽物の種類の名前に空白と大文字を混ぜたのは、そろえ方（r1）を見るため。
- `--json` のキー `causes`・`kinds`・`repeat` は Sakka の案（チェックがキーと値で見るので決めた）。
- 直す前の道具では、s1-c1 は `同じ種類が 2 回め` が出ないので落ちる。s1-c2 は daemon-investigate が入っていれば通る（出ないことの確かめで、直した証拠にはならない）。s2-c1・s2-c2 は数えないので落ちる。s3-c1 は README に書かれていないので落ちる。
- チェックの書き方は daemon-auto-fix のメモのとおり。偽の開発役と偽の調べ役で確かめ、本物のモデルは呼ばない。
- リスクフラグの条件にはどれも当たらない（台本の発見を数えるだけで、他社のアプリには頼らない。調べ役を呼ぶ所は daemon-investigate と investigate-command）。先行調査は作らない。
- 2026-12-10（夜）: daemon-investigate の範囲を縮めた（とりまとめ役の仮決め。発見には仕分け・細かい種類・全文の場所だけを入れ、見立ての文は入れない）。この行が数えて書くのは仕分けと細かい種類と前の発見の id と、Kantoku が決まった文で書く 1 行だけなので、要件もチェックも変えていない。daemon-investigate が入れば、先行調査 investigator-user-memory を待たずに作り始められる。daemon-investigate は、形の合わない細かい種類の名前を発見に入れない（その r11）ので、そういう発見は数えに入らない。

## 変更の要約
- 2026-12-10: 同じ細かい種類が 2 回め以上ならカードに出し、原因ごとの数を一覧で見る確かめを書いた
