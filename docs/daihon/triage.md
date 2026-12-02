# 発見の仕分け

- `f-20261202-browser-view-access-1` [applied] browser-view spike:browser-view-access: 条件つき可を受け入れて ssh -L の転送で進める。条件は r9 と土台 s4-c1 で覆われているのでチェックは変えず、土台確認は実装後に s4-c2・s4-c3 と 1 回にまとめることを browser-view のメモに書いた
- `f-20261202-sakka-auto-commit-stuck-1` [declined]: 解決済み。原因は機能ではなく、見張りの再実行用スクリプトの書き方（全角かっこの直前の変数を bash 3.2 が変数名の一部と読んだ）で、見張りがスクリプトを作り直して 12 個とも通ったので、台本は変えない
