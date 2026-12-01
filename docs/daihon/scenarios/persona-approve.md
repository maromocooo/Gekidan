---
id: persona-approve
---

## 概要
Yakusha の振る舞いはすべてペルソナ定義から決まるので、ペルソナだけはオーナーが読んで承認する。
承認したあとでペルソナが書き換わったら、古い承認のまま通し稽古が走らないように、未承認に戻ったことが分かるようにする。

## 要件
- r1: どのペルソナが承認済み・未承認・承認後に変更ありかが分かる
- r2: コマンド 1 つで、今のペルソナの中身を承認として記録できる
- r3: 承認したあとにペルソナのファイルが変わると、未承認に戻る
- r4: 存在しないペルソナは承認できず、記録も変わらない

## ステップ

### Step 1: 承認の状態を見て、承認する
- [auto] s1-c1: `rm -rf ~/Gekidan/.tmp/try-persona && cp -R ~/Gekidan/Daihon/examples/v2 ~/Gekidan/.tmp/try-persona && cd ~/Gekidan/.tmp/try-persona && daihon status` を実行する → ペルソナの欄に `solo-dev` が「承認済み」、`two-machine-dev` が「承認後に変更あり」と出る
  - covers: r1
- [auto] s1-c2: 続けて `daihon approve persona two-machine-dev` のあと `daihon status` を実行する → 終了コード 0 で、`two-machine-dev` が「承認済み」になり、`daihon/state/approvals.json` の `two-machine-dev` の日時が今の日時になる
  - covers: r2

### Step 2: 書き換わったら戻る
- [auto] s2-c1: 続けて `printf '%s\n' '- 長い説明文は読まない' >> daihon/personas/solo-dev.md` のあと `daihon status` を実行する → `solo-dev` が「承認後に変更あり」と出る
  - covers: r3
- [auto] s2-c2: 続けて `daihon approve persona nobody` を実行する → 終了コード 1 で `nobody` というペルソナがないと出て、`daihon/state/approvals.json` は変わらない
  - covers: r4
