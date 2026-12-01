---
id: validate-script
---

## 概要
台本は Sakka が書くので量が多く、オーナーは全部を読まない。そのかわり、入れてはいけないもの（使う人のいない機能、理由なく消えた機能、テストがあるだけの確認、中身に紛れ込んだ状態）は、形式チェックが入口で止める。
形式チェックが通っていれば、台本の最低限の筋は通っていると分かるようにする。指摘は、どのファイルのどの行を直せばよいかが分かる形で出る。

## 要件
- r1: ペルソナのないシナリオや、存在しないペルソナを書いたシナリオは、エラーとして止まる
- r2: 理由のない見送りは、エラーとして止まる
- r3: テストがあることだけを確かめるチェックと、理由のない人の確認は、警告される
- r4: 中身に状態（`[x]` などの印）を書いたチェックは、エラーとして止まる
- r5: 指摘には規則のコードと、ファイルと行が出る
- r6: 正しい台本（見本と Gekidan 自身の台本）は、エラーなしで通る

## ステップ

### Step 1: 正しい台本が通る
- [auto] s1-c1: `rm -rf ~/Gekidan/.tmp/try-validate && cp -R ~/Gekidan/Daihon/examples/v2 ~/Gekidan/.tmp/try-validate && cd ~/Gekidan/.tmp/try-validate && daihon validate` を実行する → 終了コード 0 で、エラー 0 件・警告 2 件（`V2-LIST-RISK-NOSPIKE` と `V2-STATE-SCRIPT`）と出る
  - covers: r6
- [auto] s1-c2: `cd ~/Gekidan && daihon validate` を実行する → 終了コード 0 で、`docs/daihon` が v2 の台本として検証され、エラー 0 件と出る
  - covers: r6

### Step 2: 使う人のいないシナリオと、理由のない見送りが止まる
- [auto] s2-c1: `rm -rf ~/Gekidan/.tmp/try-validate && cp -R ~/Gekidan/Daihon/examples/v2 ~/Gekidan/.tmp/try-validate && cd ~/Gekidan/.tmp/try-validate && perl -pi -e 's/ \@solo-dev:/ \@nobody:/ if /session-start/' daihon/scenarios.md && daihon validate` を実行する → 終了コード 1 で、`daihon/scenarios.md` の `session-start` の行番号と `V2-LIST-PERSONA` が出る
  - covers: r1, r5
- [auto] s2-c2: `rm -rf ~/Gekidan/.tmp/try-validate && cp -R ~/Gekidan/Daihon/examples/v2 ~/Gekidan/.tmp/try-validate && cd ~/Gekidan/.tmp/try-validate && perl -pi -e 's/ \@solo-dev:/:/ if /session-start/' daihon/scenarios.md && daihon validate` を実行する → 終了コード 1 で、`daihon/scenarios.md` の `session-start` の行番号を指すエラーが出る
  - covers: r1, r5
- [auto] s2-c3: `rm -rf ~/Gekidan/.tmp/try-validate && cp -R ~/Gekidan/Daihon/examples/v2 ~/Gekidan/.tmp/try-validate && cd ~/Gekidan/.tmp/try-validate && perl -ni -e 'print unless /^  - reason:/ && !$n++' daihon/scenarios.md && daihon validate` を実行する → 終了コード 1 で、`cloud-sync` の行に `V2-LIST-REASON` が出る
  - covers: r2, r5

### Step 3: テストがあるだけの確認と、中身に紛れた状態が見つかる
- [auto] s3-c1: `rm -rf ~/Gekidan/.tmp/try-validate && cp -R ~/Gekidan/Daihon/examples/v2 ~/Gekidan/.tmp/try-validate && cd ~/Gekidan/.tmp/try-validate && printf '%s\n' '- [auto] s2-c2: cargo test を実行する → 自動テストが通る' >> daihon/scenarios/session-start.md && daihon validate` を実行する → 終了コード 0 のまま、`daihon/scenarios/session-start.md` の追加した行に `V2-CHECK-TESTONLY` の警告が出る
  - covers: r3, r5
- [auto] s3-c2: `rm -rf ~/Gekidan/.tmp/try-validate && cp -R ~/Gekidan/Daihon/examples/v2 ~/Gekidan/.tmp/try-validate && cd ~/Gekidan/.tmp/try-validate && printf '%s\n' '- [manual] s2-c2: 実機で sample-cli list を実行する → 一覧が読みやすい' >> daihon/scenarios/session-start.md && daihon validate` を実行する → 終了コード 0 のまま、追加した行に `V2-CHECK-MANUAL-REASON` の警告が出る
  - covers: r3, r5
- [auto] s3-c3: `rm -rf ~/Gekidan/.tmp/try-validate && cp -R ~/Gekidan/Daihon/examples/v2 ~/Gekidan/.tmp/try-validate && cd ~/Gekidan/.tmp/try-validate && printf '%s\n' '- [x] [auto] s2-c2: sample-cli list を実行する → demo が出る' >> daihon/scenarios/session-start.md && daihon validate` を実行する → 終了コード 1 で、追加した行に `V2-CHECK-SYNTAX` が出る
  - covers: r4, r5
