---
id: own-script-macos-ci
deadline: 2027-01-08
risk:
  - third-party-app
---

## 問い
GitHub Actions の macOS（macos-latest）で、Gekidan のリポジトリをサブモジュールごと取り、daihon・kantoku・sakka をビルドして、Gekidan 自身の台本全体をモデルなしで 1 回見張り終えられるか？

## 背景
Gekidan 自身の台本の見張りは、手元の Mac Studio でしか回していない。再実行用スクリプトの多くは、手元の置き場所（Gekidan のフォルダと、道具の置き場所）や、手元にある道具（Node、jq、gh など）を前提にしている。CI の macOS でどれだけがそのまま回り、どれだけが環境の違いで落ちるかは分かっていない。手元の台本全体のモデルなしの見張りは 3 分ほどだが、CI では 3 つの道具のビルドが先に要る。

## 合格条件
- p1: GitHub Actions の macos-latest で、Gekidan のリポジトリをサブモジュールごと取り、Daihon・Kantoku・Sakka をそれぞれ `cargo build --release` する → 3 つとも終了コード 0 で、`daihon`・`kantoku`・`sakka` ができる
- p2: 続けて、Gekidan のリポジトリのルートで、モデルの鍵を渡さずに、台本全体をモデルなしで 1 回見張る → 見張りが最後まで走り、通った・落ちた・モデルが要る・確かめられない（終了コード 77）の件数の集計が出る
- p3: p2 で落ちたチェックを 1 つずつ読む → どれも、落ちた理由が CI の環境の違い（置き場所、道具、ネットワークなど）か、手元でも落ちるものかに分けられ、その一覧が根拠に残る

## 試し方
Gekidan のリポジトリの試し用のブランチに、macos-latest で p1・p2 を別のステップとして走らせる CI を置き、run のステップごとの結果とログで合格条件を付ける。管理者の権限は使わず、モデルの鍵も渡さない。見張りの結果は CI の中だけのもので、台本の状態として commit しない。
結果は「CI の macOS で」の可・条件つき可・不可として記録し、根拠に run の URL を書く（linux-ci-pass の CI の結果を記録する口ができていれば、その口で）。

## 不可のとき
- portable-scripts のあと、Linux（ubuntu-latest）で同じ見張りを走らせる（別方式）
- 台本全体ではなく、CI の環境で回るシナリオだけを見張る（範囲を縮める）
- own-ci-watch を見送り、手元の見張りの結果だけで足りるとする
