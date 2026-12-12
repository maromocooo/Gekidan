# シナリオ一覧

Gekidan を使うオーナーが何をするかを 1 行ずつ並べる。詳細（要件と手順）は、着手が近いものだけ `scenarios/<id>.md` に書く。
優先度は 2026-12-02 の夜間作業の順（Daihon v2 → Kantoku の見張りとデーモン → Sakka → 残り）に合わせている。
2026-12-03: 12/2 のドッグフーディングの改善点から 3 本を足した。作る順は recheck-before-merge → rerun-before-done → real-check-once（オーナー）。1 本ずつ修正ループに渡すので、互いに after で縛らない。
2026-12-03（オーナーの回答のあと）: 作る順は browser-view（ビューアーの 5 つ）→ recheck-before-merge → rerun-before-done → real-check-once。real-check-once のボタンは browser-view のページに乗るが、browser-view には人の確認が残るので after では縛らない。
2026-12-03（2 回目の回答のあと）: 作る順は browser-view（あなたがやることの小さな直し）→ recheck-before-merge → rerun-before-done → real-check-once → linux-ci-pass（オーナー）。互いに after で縛らない。daemon-auto-fix は次の段で、使用量の上限の決め方と一緒に作る（オーナー）。
2026-12-03（3 回目の回答のあと）: 作る順は browser-view（s1-c15）→ recheck-before-merge → rerun-before-done → real-check-once → linux-ci-pass → portable-scripts → own-ci-watch（オーナー）。after で縛るのは、オーナーが言った watch-on-linux → linux-ci-pass だけ。own-ci-watch の先行調査への after は、リスクフラグの決まりによるもので、作る順の縛りではない。
2026-12-03（4 回目の回答のあと）: 作る順の次は rerun-before-done（recheck-before-merge は 12/3 にできた）。own-ci-linux（own-ci-watch のあとで Linux の job を足す）と quick-start（最初の 10 分の体験の段）を 1 行ずつ足した。詳細はまだ書かない。
2026-12-03（5 回目の回答のあと）: stale-on-testbed（試験台や見本が変わったら検証待ちに戻る）を足した。作る順は rerun-before-done → stale-on-testbed → real-check-once → linux-ci-pass → portable-scripts → own-ci-watch（rerun-before-done のあとはオーナー。すぐあとに置いたのは Sakka の案）。
2026-12-03（6 回目の回答のあと）: rerun-before-done で開発役が変えてはいけないものの範囲を、原本の場所と台本の場所に絞った（オーナー）。stale-on-testbed の言い回しもそろえた。own-ci-linux を portable-scripts のあとに縛った（オーナー）。
2026-12-03（7 回目）: watch-while-editing（見張りの最中に作業中のフォルダを変えても結果が捨てられない）を足した。作るのは Kantoku の直し 3 つ（recheck-before-merge・rerun-before-done・real-check-once）のあと（オーナー）。あわせて、12/3 に動かして見つかった穴を埋める要件とチェックを rerun-before-done と recheck-before-merge に足した（とりまとめ役が見つけた穴）。作る順は rerun-before-done（足した分）→ recheck-before-merge（足した分）→ stale-on-testbed → real-check-once → watch-while-editing → linux-ci-pass → portable-scripts → own-ci-watch。足した分の 2 つの順と、watch-while-editing を linux-ci-pass の前に置いたのは Sakka の案。互いに after で縛らない。
2026-12-03（8 回目）: browser-view の見た目の確認がもう一度落ち、オーナーが見本 v3 を置いた。browser-view と real-check-once を書き直した（同じカードを触るので持ち分を分けた）。作る順は rerun-before-done（穴の直し）→ stale-on-testbed → real-check-once と browser-view（一緒に、または real-check-once の直後に browser-view）→ linux-ci-pass → portable-scripts → own-ci-watch → own-ci-linux（オーナー）。watch-while-editing は Kantoku の直し 3 つ（recheck-before-merge・rerun-before-done・real-check-once）のあと（オーナー）。linux-ci-pass との前後は今回のオーナーの並びに無いので決めていない。互いに after で縛らない。
2026-12-03（9 回目）: watch-while-editing は real-check-once と browser-view のすぐあと、linux-ci-pass の前に作る（オーナー。お勧めどおり）。作る順は rerun-before-done（足した分）→ recheck-before-merge（止まっている分）→ stale-on-testbed → real-check-once と browser-view → watch-while-editing → linux-ci-pass → portable-scripts → own-ci-watch → own-ci-linux。互いに after で縛らない。
2026-12-03（10 回目）: script-lint（強いモデルが書いた再実行用スクリプトをモデルなしの検査に通す、「前回と同じ失敗か」を理由でも見分ける）を足した。作るのは recheck-before-merge のすぐあと、stale-on-testbed の前（オーナー）。recheck-before-merge は 12/3 に通った。作る順は rerun-before-done（足した分）→ recheck-before-merge（済み）→ script-lint → stale-on-testbed → real-check-once と browser-view → watch-while-editing → linux-ci-pass → portable-scripts → own-ci-watch → own-ci-linux。互いに after で縛らない（script-lint の after: watch-rerun は、再実行用スクリプトを使う作りが前提のため。watch-rerun は通っている）。
2026-12-03（11 回目）: script-lint は recheck-before-merge のすぐあと、rerun-before-done の残りより前に作る（オーナー。お勧めどおり）。script-lint は 12/3 の修正ループで通った（Kantoku の dev に入っている）が、書き直しの上限と詰まりの知らせを足したので、もう一度回す。作る順は script-lint（足した分）→ rerun-before-done（残り）→ stale-on-testbed → real-check-once と browser-view → watch-while-editing → linux-ci-pass → portable-scripts → own-ci-watch → own-ci-linux。互いに after で縛らない。
2026-12-03（12 回目）: 作る順を入れ替えた（オーナー。ビューアーはオーナーが実際に使うので先に確かめたい）。script-lint（足した分。続けて 2 回走らせて同じ結果になること）→ rerun-before-done（残り）→ real-check-once と browser-view の作り直し → view-choices-undo（取り消すと判断の選択肢のボタン。作り直しが長引かなければ続けて作る）→ stale-on-testbed → watch-while-editing → linux-ci-pass → portable-scripts → own-ci-watch → own-ci-linux。linux-ci-pass までがオーナーの並びで、そのあとは前の回のまま。view-choices-undo は browser-view から分けた行で、browser-view と real-check-once の上に足すので after で縛った（ほかは互いに after で縛らない）。
2026-12-03（13 回目）: fix-in-parallel（修正ループを別々の作業場所で同時に回す）を足した。作る順は script-lint（足した分。初めて通ったときの 2 回目、時間の上限、裏に残ったプロセス。1 回の修正ループにまとめる）→ rerun-before-done の残り → real-check-once と browser-view の作り直し → watch-while-editing → fix-in-parallel → stale-on-testbed → linux-ci-pass（オーナー）。fix-in-parallel ができたら、stale-on-testbed と linux-ci-pass を最初の「2 本同時」として回す（オーナー）。view-choices-undo は今回のオーナーの並びに無いので、前の回のとおり browser-view の作り直しのすぐあと（長引けば次の回）のまま。portable-scripts → own-ci-watch → own-ci-linux は linux-ci-pass のあとのまま。after で縛ったのは fix-in-parallel → watch-while-editing だけ（オーナー）。
2026-12-03（15 回目）: fix-stop-on-script（開発役が「台本の側の食い違い」と報告したら、残りの試行を回さずに修正ループを止め、詰まりとして Sakka に渡す）を足した（オーナー）。あわせて、13 回目の問いへの答えを script-lint（r20・r21）と browser-view（r31）に足した。いつ作るか（次の修正ループの切れ目、real-check-once と browser-view の作り直しの前か、後か）は、とりまとめ役がオーナーに聞く。browser-view の r31 は、browser-view の作り直しと一緒に作ればよい。
2026-12-03（16 回目）: 作る順は script-lint（足した分）→ fix-stop-on-script → real-check-once と browser-view の作り直し（オーナー）。fix-stop-on-script と script-lint に、15 回目の問いへの答え（どれもお勧めどおり）を足した。互いに after で縛らない。
2026-12-04 未明: browser-view の作り直し（先に出す分）・real-check-once・rerun-before-done・script-lint・fix-stop-on-script は済んだ（とりまとめ役が確かめた事実）。作る順は watch-while-editing → fix-in-parallel → stale-on-testbed → linux-ci-pass（オーナーが 12/3 夜に決めた）。watch-while-editing の詳細を書いた。fix-in-parallel は、作る直前にオーナーが 2 つ（直す場所が重ならないことの決め方、人の記録と状態の置き場）を確かめ直すので、朝まで作らない。view-choices-undo は前の回のとおり「browser-view の作り直しのすぐあとの回」のままで、watch-while-editing との前後はオーナーの並びに無いので決めていない。portable-scripts → own-ci-watch → own-ci-linux は linux-ci-pass のあとのまま。after で縛ったのは前の回までのまま（fix-in-parallel → watch-while-editing など）。
2026-12-04（朝）: 12/4 未明までに script-lint・fix-stop-on-script・real-check-once・browser-view の作り直し・rerun-before-done の足した分・watch-while-editing・view-choices-undo が済み、オーナーの人の記録で browser-view と view-choices-undo の全部のチェックが通った（とりまとめ役が確かめた事実）。オーナーの小さな直し 2 つを view-jump-to-todo（「あなた待ち」からカードに飛ぶ）と view-change-summary（変更を何が変わったかの 1 行と件数で読む）に、新しいシナリオを view-ask（ページの中で台本について聞ける）にした。作る順は、いますぐ view-jump-to-todo → view-change-summary（公開の線とは別。どちらを先にするかと、2 本に分けたのは Sakka の案）。そのあと公開の線: fix-in-parallel（オーナーの確認 2 つを待っている）→ stale-on-testbed と linux-ci-pass（最初の 2 本同時）→ portable-scripts → own-ci-watch → own-ci-linux → dev を main に入れる判断の材料 → quick-start → README の英語化。view-ask は公開の線のあと（オーナー。例のアプリとの前後は決まっていない）。互いに after で縛らない（新しい 3 本の after は、上に足す土台の browser-view などへのもので、作る順の縛りではない）。
2026-12-04（昼）: オーナーが公開の線を 5 つの条件に短くした（メモの「公開の線」）。作る順は、いますぐ view-jump-to-todo の足した分 → view-change-summary（線とは別。オーナー）。そのあと線の中: quick-start → readme-english → app-separate-db →（条件 5 は v1-read で足りると見た。Sakka の読み）→ dev を main に入れる判断の材料。readme-english を quick-start のあとにしたのは、README の Quick start の節を quick-start が作るため（after でも縛った）。app-separate-db との前後はとりまとめ役の並びのまま（順は任せる、とオーナー）。fix-in-parallel を線の中に残すかは、オーナーが見積もりを見て決める。残すなら、オーナーの (3) のとおり own-script-anywhere を先に作り（after で縛った）、quick-start のあとに own-script-anywhere → fix-in-parallel を置く。recheck-base-merged・copy-link-build-only・fix-stop-owner-return（朝の報告でオーナーが「お勧めどおり」とした 3 つ）をいつ作るか（公開の前か後か）は、とりまとめ役がオーナーに聞いている。12/4 朝の並び（fix-in-parallel → stale-on-testbed と linux-ci-pass → portable-scripts → own-ci-watch → own-ci-linux → … → quick-start → README の英語化）は、この回の並びで置き換えた。線の外に出す候補の行は、オーナーが決めるまでそのまま残す（候補の案はメモの「公開の線」）。
2026-12-04（夕）: オーナーが線の外を決めた（候補の表のとおり、戻すものは無い。fix-in-parallel と own-script-anywhere も線の外。recheck-base-merged・copy-link-build-only・fix-stop-owner-return は公開のあと）。readme-own-project（Gekidan の README の Project status を具体的にし、Quick start の次に「自分のプロジェクトで使い始める」節を足す）を足した。線の中の残りは app-separate-db（オーナーの人の確認待ち）と readme-own-project で、どちらも公開の案内の前に作る。dev を main に入れるのは readme-own-project を待たなくてよいが、案内の前に入れる（オーナー）。互いに after で縛らない（readme-own-project の after: readme-english は、README の英語の土台の上に足すため）。
2026-12-06（昼）: 次の版（「Gekidan に頼むだけで開発が進む」）の B の 3 つを、行の案 12 本にした（グループ「次の版」。オーナーの答えを待つ案で、詳細はまだ書かない）。作る順の案は一覧の並びのとおりで、#53 と #62 → (#51 は答えしだい) → Sakka を呼ぶ形 → 様子を見る → 順番待ちに入れる口 → デーモンが回す → デーモンが入れる → 頼む・答える・新しいプロジェクト（Sakka の案。とりまとめ役の見当とほぼ同じ）。要件の案と聞きたいことはメモの「次の版」。
2026-12-06（夕）: daemon-auto-fix の詳細を書き、3 本に分けた（daemon-auto-fix → daemon-fix-rebuild → sakka-busy-refuse の順に 1 本ずつ修正ループを回す。Sakka の案）。そのあとは daemon-auto-merge → gekidan-ask → … のまま。くわしくはメモの「次の版」。
2026-12-06（夜）: 残りの 4 本（daemon-auto-merge・gekidan-ask・gekidan-answer・gekidan-new-project）の詳細を書き、gekidan-ask から預かる分を gekidan-ask-hold に分けた。作る順は一覧の並びのとおり daemon-auto-merge（Kantoku）→ gekidan-ask → gekidan-ask-hold → gekidan-answer → gekidan-new-project（どれも Gekidan の入口）の順に 1 本ずつ修正ループを回す（Sakka の案）。Daihon を変える行は無い。くわしくはメモの「次の版」。
2026-12-07: tag（0.2.0）の前に入れる直し 2 つ（#65 の直しと、「中から呼ばれた」ことを示す別の印）を 5 本にした（グループ「v0.2.0 の前に」）。作る順は一覧の並びのとおり fix-verdict-all-auto → daemon-merge-all-auto → inside-run-mark → script-keep-inside-mark → answer-by-agent の順に 1 本ずつ修正ループを回す（Sakka の案。とりまとめ役の見立てとほぼ同じ）。そのあとはオーナーの順のとおり、本物での試し → 版上げ → main に早送り → tag。前からあるチェックの文を 41 個直した（どれも直す前の道具でも直したあとの道具でも通る形）。くわしくはメモの「v0.2.0 の前に」。
2026-12-07（2 回目）: オーナーのくわしい答え（質問 24 個の全部）を受けて、answer-by-agent を代理の答えとして記録する形に直し、#64 を入れた。tag の前の行を 3 本足した（script-mark-reset・gekidan-ci・gekidan-build-info）。作る順はオーナーの a〜d のとおり、一覧の並びの fix-verdict-all-auto → daemon-merge-all-auto → inside-run-mark → answer-by-agent → script-keep-inside-mark → script-mark-reset → gekidan-ci → gekidan-build-info（answer-by-agent を script-keep-inside-mark の前に動かしたのは Sakka の案）。そのあと本物での試し → 版上げ → main に早送り → tag。tag のあとの行を 4 本置いた（グループ「v0.2.0 のあと」。cli-usage-limit が最初）。くわしくはメモの「v0.2.0 の前に」。
2026-12-07（3 回目）: gekidan の CI の 2 回目の run が、テストのたまの落ちで失敗した（とりまとめ役が確かめた事実）。直す行 gekidan-test-steady を、gekidan-build-info のあと、本物での試しの前に足した（tag の前。gekidan-ci は通っているので別の行にした）。くわしくは詳細のメモ。
2026-12-08: オーナーの順の f（版上げ 0.2.0）を、グループ「版を 0.2.0 に上げる」にした。0.1.1 のときの daihon-version-up と version-set-pin を 0.2.0 に書き直してこのグループに移し、gekidan の分を gekidan-version-up として足した。作る順は一覧の並びのとおり daihon-version-up →（とりまとめ役が Daihon の dev に入れて push、CI が通る）→ gekidan-version-up → version-set-pin。くわしくはメモの「版を 0.2.0 に上げる」。
2026-12-08（2 回目）: オーナーが tag の前に README に足すと決めた 3 つ（12/7 の試しの事実と、まだ見ていない道、#69、#70）を、1 本の行 readme-tag-notes にした（グループ「tag の前に README を足す」）。版上げとは別の行で、互いに after で縛らない。くわしくはメモの「tag の前に README を足す」と詳細のメモ。
2026-12-08（3 回目）: オーナーが tag の前にもう 1 つ直すと決めた serde_json の版（警告 2 件）と、同じ流れの README の 2 か所を、3 本の行にした（グループ「tag の前に serde_json と README を直す」）。作る順は一覧の並びのとおり serde-json-bump →（とりまとめ役が Daihon の dev に入れて push、CI が通る）→ serde-json-pin。readme-ci-facts は直すファイルが重ならないので、いつ回してもよい。くわしくはメモの「tag の前に serde_json と README を直す」と詳細のメモ。
2026-12-08（4 回目）: tag v0.2.0 のあと。Issue #70（頼むたびに Sakka が承認済みのペルソナを書き換え、毎回承認で止まる）を直す行 persona-keep-approved を、グループ「v0.2.0 のあと」の cli-usage-limit のすぐあとに足し、詳細まで書いた（オーナー: 使用量の上限の先行調査の次）。直すのは Sakka だけ。Gekidan の README の #70 の項目の書き直しは、この行に入れていない（聞きたかったこととして出した）。くわしくは詳細のメモ。
2026-12-08（5 回目）: Issue #66 の続き（修正ループの判定の前の道具の比べで、リポジトリの外のソースから作られた `gekidan` が何も言わずに外される）を直す行 gekidan-outside-source を、persona-keep-approved のすぐあとに足し、詳細まで書いた（オーナー: 順の 3）。直すのは Kantoku だけで、まず `gekidan` だけ。もとの原因（写しの中のビルドが本物の置き場を上書きする）は copy-link-build-only の話で、この行では直さない。くわしくは詳細のメモ。
2026-12-08（6 回目）: Issue #67（承認のあと・依存先が通ったあとに、入れなかった行をだれも順番待ちに入れない）を直す行 enqueue-when-ready を、gekidan-outside-source のすぐあとに足し、詳細まで書いた（オーナー: 順の案「#67: 承認や依存先が済んだら、入口が自分で順番待ちに入れる」のとおり）。直すのは Gekidan の入口 `gekidan` だけ。だれが入れるか（入口の待つ役）と待つ期限は、代理の答えのお勧めで仮に決めた（聞きたかったこと）。前からあるチェックの文は変えていない。くわしくは詳細のメモ。
2026-12-08（7 回目）: Issue #69（デーモンだけが回すプロジェクトで、承認の記録をだれも commit しない）を直す行を、リポジトリごとに 2 本にして enqueue-when-ready のすぐあとに足し、詳細まで書いた（オーナー: 順の 5）。approve-commit は Daihon の CLI（設定で有効なら `daihon approve` がその場で承認の記録だけを commit する。共通の部品は変えず、Kantoku と Sakka の指す commit は動かさない）、new-approve-commit は Gekidan の入口（`gekidan new` が設定を有効にして書く）と README。作る順は approve-commit →（とりまとめ役が Daihon の dev に入れて push、CI が通る）→ new-approve-commit。だれが commit するか、設定で有効にする形、回しているあいだは commit しないことは、代理の答えのお勧めで仮に決めた（聞きたかったこと）。前からあるチェックの文は変えていない（readme-tag-notes の要件 r3 の文だけ書き足した）。くわしくは詳細のメモ。
2026-12-08（8 回目）: Issue #73（Sakka のテストが、共有の git の設定ファイルの書き直しの取り合いで 3% ほど落ちる）を直す行 sakka-test-steady を、new-approve-commit のすぐあとに足し、詳細まで書いた（オーナー: 次の最初は #73、そのあと #72 → 6 → 7 → 8 → 9）。直すのは Sakka のテストのコードだけ（代理の答え）。形は gekidan-test-steady に合わせた。前からあるチェックの文は変えていない。くわしくは詳細のメモ。
2026-12-08（9 回目）: Issue #72（デーモンが開発役の CLI の使用量の上限を見分ける所の穴 3 つ）を直す行を 2 本にして、sakka-test-steady のすぐあとに足し、詳細まで書いた（オーナー: #73 の次に #72）。worker-error-text は修正ループの記録に CLI がエラーとして出した文を別に残す行、daemon-limit-any-exit はデーモンがその文と標準エラーに上限の文を当てて終了コード 0 でも止まる行（既定の文・状況の表示・README を含む）。作る順は worker-error-text → daemon-limit-any-exit（after で縛った）。どちらも Kantoku だけを直し、偽の `claude`・`codex` で確かめる。先行調査 cli-usage-limit-exit と行 cli-usage-limit はそのまま残した。前からあるチェックの文は変えていない（daemon-auto-fix の要件 r10 の文だけ書き足した）。くわしくは詳細のメモ。
2026-12-08（10 回目）: Issue #68（再実行用スクリプトの検査が `env -i` を全部「目印を外す書き方」として弾く）を直す行を、リポジトリごとに 2 本にして daemon-limit-any-exit のすぐあとに足し、詳細まで書いた（オーナー: 順の 6）。script-env-i-keep-marks は Kantoku（2 つの印を両方渡す `env -i` を外す書き方に数えない検査と、強いモデルへの頼みの文と README）、skill-env-i-form は Sakka（スキルの文）。作る順は script-env-i-keep-marks → skill-env-i-form（after で縛った）。直す形はオーナーの言葉（12/7・12/8 未明）のとおり。前からあるチェックの文は変えていない（script-keep-mark・script-keep-inside-mark の要件の文だけ書き足した）。くわしくは詳細のメモ。
2026-12-08（11 回目）: Issue #74（台本全体を見張り直すたびに、落ち続けているシナリオごとに「止まっている」の発見が 1 つずつ足される）を直す行 stuck-once-until-triaged を、skill-env-i-form のすぐあとに足し、詳細まで書いた（オーナー: 順の 7、「詰まり」の知らせと一緒）。直すのは Kantoku だけ。直し方の向き（仕分けていない発見があるあいだは足さない、修正ループとデーモンの詰まりは変えない）は代理の答えのとおり。いまある「止まっている」の発見 80 件（copy-link-build-only・stale-on-testbed・first-verify・linux-ci-pass・portable-scripts の繰り返し）は、代理の答えのとおり「まだ作っていない行。修正ループで作る」の 1 つの決定でまとめて triage.md に [declined] で仕分けた。作る順の案は copy-link-build-only → stale-on-testbed → first-verify → linux-ci-pass → portable-scripts（代理の答え）。5 本の行と、stuck-notify のチェックの文は変えていない。くわしくは詳細のメモ。
2026-12-08（12 回目）: stuck-once-until-triaged の修正ループで、開発役が何も変えないうちに 3 つのチェックが通った（チェックが不具合を再現できていなかった）ので、チェックを直した。知らせのしきい値を 0 分にして、古い記録が入れ替わった先もしきい値より古い形で見る（s1-c1・s2-c1・s3-c1 の文を変えた）。オーナーの言葉（12/8 夕）のとおり、知らせを抑えたときに見張りの出力に 1 行出すことを、この行の説明と要件 r4・チェック s1-c2 に足した（行の形は代理の答え）。「id が動くこと自体を直す」は順の 8 に回し、この行には足していない。ほかの行は変えていない。くわしくは詳細のメモ。
2026-12-08（13 回目）: stale-on-testbed の修正ループの判定が「merge しない」になった（approve-commit の s3-c2 が落ちるようになった）。台本の側の食い違いと仕分け、approve-commit の r7 と s3-c2 から「Kantoku と Sakka の指す commit から共通の部品を変えない」を外し、commit の処理が CLI の側にあるかで見る形にした（代理の答え）。あわせて、あとで要る行 originals-one-place を未詳細で stuck-once-until-triaged のすぐあとに足した（代理の答え。作るのは stale-on-testbed が入ったあと）。stale-on-testbed とほかの行は変えていない。くわしくは approve-commit の詳細のメモと、下のメモ。
2026-12-08（14 回目）: stale-on-testbed が dev に入ったので、originals-one-place の詳細を書いた（とりまとめ役の依頼。要件は代理の答えの案のとおり）。Kantoku と Sakka の指す Daihon の commit を指紋の口がある commit に合わせ、見張りの指紋を共通の部品で作る。チェックは commit の番号を決め打たない。あわせて「止まっている」の発見 5 件（-stuck-16）を前と同じ決定で仕分けた（copy-link-build-only と stale-on-testbed は、もう作って dev に入った）。ほかの行は変えていない。くわしくは詳細のメモ。
2026-12-09: Issue #77（`kantoku spike run` が結果と試作の箱を commit せず、デーモンだけが回すプロジェクトでは、デーモンが「commit していない変更がある」で待ち続ける）を直す行を、リポジトリごとに 2 本にして originals-one-place のすぐあとに足し、詳細まで書いた（オーナー: 残りの 4 本より先）。spike-run-commit は Kantoku（設定で有効なら `kantoku spike run` が、自分が書いた結果・発見・試作の箱だけをその場で commit する）、new-spike-commit は Gekidan の入口（`gekidan new` が設定を有効にして書く）と README。形は approve-commit・new-approve-commit に合わせた。作る順は spike-run-commit →（とりまとめ役が Kantoku の dev に入れて push、CI が通り、`kantoku` を作り直す）→ new-spike-commit（after で縛った）。だれが commit するか、設定で有効にする形、設定のキーの名前は、代理の答えのお勧めで仮に決めた（聞きたかったこと）。前からあるチェックの文は変えていない。くわしくは詳細のメモ。
2026-12-09（2 回目）: linux-ci-pass（12/3 に書いた。チェック 11 個のうち落ちた 5 個）を、修正ループで作れる形に組み直した（とりまとめ役の依頼。分け方は代理の答え）。linux-ci-pass は push のあとに見張りだけで確かめる行にし（quick-start-ci と同じ扱い）、作る所を 3 本に分けて、そのすぐ上に置いた。作る順は一覧の並びのとおり kantoku-ci-test（Kantoku の CI でテストを回す。詳細まで書いた）→ readme-ci-badge（README の印。印のブランチをオーナーに聞くので未詳細）→ ci-result-record（CI の結果の記録の口。形をオーナーに聞くので未詳細）→（とりまとめ役が push して CI が通る）→ linux-ci-pass を見張る。linux-ci-pass は 3 本に after で縛った。要件の中身は変えず、変えたのは Sakka も `dev` を見ることと、`origin` を見なくてよい README の一文の確かめを作業中のフォルダで見る形にしたこと。くわしくは linux-ci-pass と kantoku-ci-test の詳細のメモ。
2026-12-09（3 回目）: linux-leftover-check を入れて push したら、Kantoku の CI（Linux）で別のテストが 2 本落ちた（テストが、動かす機械に git の名義が設定されていることに頼っていた。とりまとめ役が確かめた事実）。直す行 kantoku-test-no-git-name を linux-leftover-check のすぐあとに足し、詳細まで書いた（とりまとめ役の依頼。要件とチェックは代理の答えの案のとおり）。linux-ci-pass をこの行にも after で縛った（push のあとの CI が通るにはこの直しが要るため）。ほかの行のチェックの文は変えていない。くわしくは詳細のメモ。
2026-12-09（4 回目）: portable-scripts（12/3 に書いた。チェック 5 個のうち落ちた 4 個）を、linux-ci-pass と同じく、作る行ではなく見張りだけで確かめる行に組み直した（とりまとめ役の依頼。分け方は代理の答えをもとにした Sakka の判断）。作る所を 3 本に分けて、そのすぐ上に作る順に置いた: script-os-rule（Kantoku の強いモデルへの頼みに決まりを足す。詳細まで書いた）→ skill-os-rule（Sakka のスキルに決まりを足す。詳細まで書いた）→ own-scripts-no-mac-tools（いまあるチェックの文とスクリプトを直す。修正ループでは作れないので未詳細。やり方は portable-scripts の詳細のメモ）。要件の中身は変えていない。あわせて、オーナーが 12/8 夜に足すと決めた行 own-check-gekidan-target（gekidan をビルドするチェックが、作業中のフォルダと共有するビルドの置き場に書かない）を portable-scripts のすぐ下に置き、詳細まで書いた。この行も、開発役が直すコードは無く、Sakka がチェックの文を直して見張りの強いモデルがスクリプトを作り直す流れで作る。前からあるほかの行のチェックの文は変えていない。くわしくは各詳細のメモ。
2026-12-09（5 回目）: Issue #81（Sakka が台本を書いている最中に、デーモンが同じ作業中のフォルダで次の修正ループを始める）を直す行を、リポジトリごとに 3 本にして、オーナーの言葉のとおり readme-ci-badge と ci-result-record のすぐ上に置き、詳細まで書いた（とりまとめ役の依頼）。作る順は一覧の並びのとおり sakka-writing-mark（Sakka が書いているあいだ `.kantoku/sakka-writing.json` を置き、終われば消す）→ daemon-wait-sakka（デーモンがその印を見て待ち、状況の表示に出す。手で打つ修正ループは注意だけ）→ status-sakka-writing（`gekidan status` に出す）。after で縛った。印の場所、知らせを書かないこと、手で打つ修正ループを断らないことは Sakka の仮決め（聞きたかったこと）。前からあるチェックの文は変えていない。くわしくは各詳細のメモ。
2026-12-09（6 回目）: Issue #82（強いモデルが書いた再実行用スクリプトが絶対パスの検査で置かれず、下書きも当たった行も残らない）と Issue #84（ページの判断で dev に入れたあと、次の回が前の回で通ったチェックでまた判断待ちになる）を直す行を、status-sakka-writing のすぐ下に作る順（#82 → #84）で足した（とりまとめ役の依頼。オーナーの言葉「#81 の次でかまいません」「#82 を先に入れてください」）。#82 は 4 本に分けた: script-reject-keep-draft（下書きと当たった行を残す。案 b。オーナーの言葉のとおり最初）→ script-path-after-var（変数のあとの home を当てない。案 d）→ script-path-retry（同じ見張りで書き直させる。案 a）→ fix-unplaced-not-failed（判定と知らせで「落ちた」と分ける。案 c。3 回の数に入れるかをオーナーに聞くので未詳細）。案 e は足さなかった（script-path-after-var のメモ）。#84 は decision-merge-baseline の 1 本。どれも Kantoku を直す。前からあるチェックの文は変えていない。くわしくは各詳細のメモと、下のメモ。
2026-12-09（7 回目）: オーナーが足したい機能「詰まったときの調べ役」を、グループ「詰まったときの調べ役」に 7 本の行と先行調査 2 つにして、一覧の最後に置いた（とりまとめ役の依頼。今回は行と質問まで。詳細は書いていない。順番待ちには入れない）。足りない記録の 2 本（stuck-same-reason・stuck-materials）→ 最初の段（investigate-command・daemon-investigate）→ 仕分けの記録（stuck-cause-repeat）→ 次の段（investigate-multi・investigate-rebuttal）の順。#82 の行（script-reject-keep-draft・fix-unplaced-not-failed）のあとに after で縛った。くわしくは下のメモ。
2026-12-09（8 回目）: Issue #85（Kantoku の `dev` の Linux の CI で、見張りのテストが 1 本だけ、強いモデルの呼び出しが 1 回多くて落ちた）を直す行 script-start-busy-retry を、decision-merge-baseline のすぐ下（readme-ci-badge より上）に足し、詳細まで書いた（とりまとめ役の依頼。CI が赤い commit を Gekidan の `dev` が指せないので、ほかの行より先に作る）。Kantoku の再実行用スクリプトの起動が「Text file busy」で断られたら、起動の所だけ少し待ってやり直す。落ちたテストの中身は変えない（オーナーの今夜の決まり）。linux-ci-pass をこの行にも after で縛った。前からあるチェックの文は変えていない。くわしくは詳細のメモ。
2026-12-10（2 回目）: オーナーの答え（案 C、v0.2.1 として出す）を受けて、v0.2.1 を出すための行をそろえた（とりまとめ役の依頼）。example-deadline-steady をオーナーの答えに合わせて直し（原本の期限はとりまとめ役が修正ループの前に書き換える。形式チェックのテストの日付も直す）、グループ「v0.2.1 を出す」を足した。作る順は一覧の並びのとおり example-deadline-steady → yanked-crates-swap（取り下げられた版の入れ替え。4 つのリポジトリを 1 本で）→ daihon-version-up →（とりまとめ役が Daihon の dev に入れて push、CI が通る）→ gekidan-version-up → readme-v021-note → version-set-pin。版上げの 3 本は 0.2.0 のときと同じく新しい行にせず 0.2.1 に書き直して、このグループに移した（グループ「版を 0.2.0 に上げる」は空になったので見出しを消した）。`main` とタグは行にしない。くわしくはメモの「v0.2.1 を出す」と各詳細のメモ。
2026-12-10（3 回目）: 「詰まったときの調べ役」の質問 8 つにオーナーの答え（全部お勧めのとおり）が出たので、最初の段の 5 本（stuck-same-reason・stuck-materials・investigate-command・daemon-investigate・stuck-cause-repeat）の詳細を書いた（とりまとめ役の依頼）。次の段の 2 本は未詳細のまま、質問 8 の答えを `tags` に書いた（`after` には台本の中の id しか書けないため）。同じ理由で 2 回めに止めることとぶつかる前からある 2 つのチェック（daemon-auto-fix の s3-c1、daemon-auto-merge の s1-c2）に、止めない設定を足した（期待は変えていない）。作り始めるのは v0.2.1 と別のプロジェクトの作業のあと（とりまとめ役）。くわしくはメモの「詰まったときの調べ役」と各詳細のメモ。
2026-12-10（4 回目）: 先行調査 investigator-readonly の結果（条件つき可。p1〜p6 は全部満たした）を、investigate-command と daemon-investigate の要件とチェックに入れた（とりまとめ役の依頼）。既定の Claude Code の呼び方を 1 か所にまとめて設定で差し替えられる形にし、偽の claude で確かめるチェックと README の確かめを足した。条件の「ユーザーの CLAUDE.md があるときの扱い」は新しい先行調査 investigator-user-memory にし、daemon-investigate の after にだけ足した。条件つき可のカードを選ぶのはオーナー。前の回の質問 3 つへのとりまとめ役の仮の答え（代理の答え）は、どれもお勧めのとおりで、要件は変えていない（stuck-same-reason・investigate-command・daemon-investigate の各メモに書いた）。発見 f-20261210-investigator-readonly-1 を仕分けた。
2026-12-10（5 回目）: 相談役が見つけた 2 つの問題（Gekidan の Issue #90・#91）を直す行を、グループ「v0.2.1 を出す」に足した（とりまとめ役の依頼。オーナーの言葉は各詳細のメモにそのまま写した）。ci-catch-failure（3 つの道具の CI が失敗を拾う。再発を止めるチェックも同じ行）→ sakka-prompt-in-file（指示の全文をファイルで渡す。先行調査 agent-read-prompt-file が先）→ readme-v021-note（Linux の Sakka の 1 文を足し、after に sakka-prompt-in-file を足した）の順。前の回の質問 2 つは、とりまとめ役がお勧めのとおりに仮に決めた（代理の答え。オーナーの追認待ち）。くわしくはメモの「v0.2.1 を出す（Issue #90・#91）」と各詳細のメモ。
2026-12-10（6 回目）: 先行調査 agent-read-prompt-file（条件つき可）を受けて、オーナーが指示の渡し方を A2（読む道具が 1 回で読みきれる大きさのファイルに分け、各ファイルの最後の行に何番めかの印を置く）に決めたので、sakka-prompt-in-file をその形に直した（とりまとめ役の依頼。オーナーの言葉は詳細のメモにそのまま写した）。claude では短い文をシステムの指示にも載せ、まとめ直されたら読み直すように言う。A2 で新しく確かめること（分けた形で切られずに読むか、道具の側で印を確かめられるか）は、前の先行調査を書き換えずに、新しい先行調査 agent-read-split-prompt にして after に足した。readme-v021-note は、Linux の文を「起こせなかった」と書くことにオーナーの答えが出た（中身は前のまま）。発見 f-20261210-agent-read-prompt-file-1 を仕分けた。
2026-12-10（7 回目）: 先行調査 agent-read-split-prompt が可（p1〜p6 を全部満たした）になったので、sakka-prompt-in-file に、1 回きりの既定の起動で Sakka が各ファイルの印を答えの `SAKKA-READ:` の行と比べ、読み落としなら失敗と知らせて commit しない要件とチェックを足した（とりまとめ役の依頼。質問は増やさず、足すだけ）。読み落としのときに止める動きは、とりまとめ役の仮決めで、オーナーの追認待ち（詳細のメモ）。
2026-12-10（8 回目）: 先行調査 investigator-user-memory が決められずに終わった（試し用の場所を渡すとサインインが通らず、モデルまで届かなかった。記録なし）ので、daemon-investigate を先行調査の「不可のとき」の 1 つめ（範囲を縮める）の形に直し、この先行調査を待たずに作り始められるようにした（とりまとめ役の依頼と仮決め。オーナーの追認待ち）。詰まりの発見（台本に commit されるもの）には、仕分け・細かい種類・全文の場所など、モデルが自由に書いた文でないものだけを入れる。見立て・根拠・頼む文の案は、git に入れない `.kantoku/investigations/` の全文で読む。広げる分は新しい行 investigate-card-text（未詳細。先行調査 investigator-user-memory を待つ）にした。stuck-cause-repeat は要件もチェックも変えていない。くわしくは daemon-investigate のメモ。
2026-12-11（1 時台）: オーナーの答えを受けて、道具の側の行を 2 本、グループ「v0.2.1 のあと」に詳細つきで足した（とりまとめ役の依頼。オーナーの言葉は各詳細の概要にそのまま写した）。gekidan-answer-stdin（`gekidan answer` に答えの文を標準入力で受ける口 `--text -`）と spike-undecided-keep-box（先行調査が「決められず」でも試作の箱を残す。Issue #94）。2 本めにあわせて、spike-run-commit の r6 と s3-c1 を直した（決められなかった回の箱だけの commit を許す形。直す前でも通る）。v0.2.1 には入れない。あわせて、12/10 の夜に仮に決めた 7 つ（調べ役のカードから見立てを外す、CI の記録を目印のあるエージェントも打てる、Gekidan の README の CI の印、など）は、オーナーが 12/11 に「7 つとも、そのままでかまいません」と追認した（各詳細のメモに追認済みと書き足した）。
2026-12-11（8 時台）: 順 8 の最初として、Kantoku が組み込みのエージェントに頼みの全文を 1 つの引数で渡している問題（Gekidan の Issue #92）を直す行 kantoku-prompt-not-arg を、グループ「順 8」に詳細つきで足した（とりまとめ役の依頼。オーナーの言葉は詳細のメモにそのまま写した）。渡し方はオーナーの言葉どおり、先行調査 kantoku-agent-prompt-input で CLI の受け取り方を確かめてからオーナーが選ぶ。再発を止めるテストは同じ行に入れた。あわせて、残っていた詰まりの発見 2 つを仕分けた（どちらも台本は変えない）。
2026-12-11（9 時台）: 順 8 の続きとして、小さな 3 本（status-spike-decisions・brief-changed-ids・view-daemon-card-words）に詳細を書き、Issue #75 を直す行 fix-tool-unknown-blocks と Issue #74 の残りを直す行 stuck-id-steady を、グループ「順 8」に詳細つきで足した（とりまとめ役の依頼）。作る順は一覧の並びのとおり（3 本 → fix-tool-unknown-blocks → stuck-id-steady）で、1 本ずつ修正ループを回す。fix-tool-unknown-blocks で期待が変わる前からあるチェック 3 つ（fix-tool-fresh の s2-c2、gekidan-outside-source の s1-c1、gekidan-build-info の s2-c2）を直した。くわしくはメモの「順 8（小さな 3 本と #75・#74）」。
2026-12-11（午後）: オーナーの「自律の線」を受けて、開発役が前からある文書を変えただけの直しをデーモンが判断を待たずに dev に入れる行 daemon-merge-doc-edits を、グループ「順 8」に 1 行だけ（詳細なし）足した（とりまとめ役の依頼）。分かれ目は質問 5 つにしてメモの「順 8（文書だけの直しを聞かずに入れる）」に書いた。答えが来てから詳細を書く。
2026-12-11（18 時台）: オーナーの答えを受けて、順 8 の 3 本に詳細を書き、own-scripts-no-mac-tools を直した（とりまとめ役の依頼）。worker-confine-project（切り替えを入れ、既定は今までどおり）を順 8 の先頭に上げ、kantoku-prompt-not-arg を標準入力の形に書き直し、daemon-merge-doc-edits（文書だけの直しと足しただけのテストを聞かずに入れる）の詳細を書いた。既定が変わって成り立たなくなる前からあるチェック 6 つ（daemon-auto-merge の s2-c1〜s2-c5、decision-merge-baseline の s1-c1）に、今までどおり聞く設定を足した。own-scripts-no-mac-tools は、browser-view から決まった置き場所の Gekidan も外す形にし、(2) の数を出した（browser-view のチェックの文は、まだ直していない）。仕分けていない発見 4 つを仕分けた。くわしくはメモの「順 8（オーナーの答え。12/11 の 18 時台）」。
2026-12-11（19 時ごろ）: 前の回の質問 Q-a〜Q-g へのオーナーの答えを、順 8 の 4 本に入れた（とりまとめ役の依頼）。daemon-merge-doc-edits に、前からあるテストの関数の中に足した直しと、必ず聞く文書を消した直しを聞く確かめを足し、worker-confine-project に、設定か版が変わったときだけ本番の前に閉じたことを試す要件と確かめを足した（1 回めの要件とチェックは変えていない）。kantoku-prompt-not-arg と own-scripts-no-mac-tools はメモだけ直した（browser-view のチェックの文は、回す直前に直す）。くわしくはメモの「順 8（Q-a〜Q-g の答え。12/11 の 19 時ごろ）」。

## シナリオ

### 台本の形式と進み具合（Daihon）
- `validate-script` [P0] @solo-dev: 形式チェックで、使う人のいない機能やテストがあるだけの確認が止まる
- `progress-status` [P0] @solo-dev: どのシナリオがどこまで通ったか、誰が何を根拠に付けたかを一覧で見る
- `script-diff` [P0] @solo-dev: 前回から足した・変えた・見送ったシナリオだけを 1 行ずつ見る
- `stale-on-edit` [P0] @solo-dev: Sakka が手順を書き換えたチェックは、検証待ちに戻る
- `stale-on-testbed` [P1] @solo-dev: 試験台や見本が変わったら、それを使うチェックの「通った」は見張りを待たずに検証待ちに戻る
  - after: rerun-before-done
- `persona-approve` [P0] @solo-dev: ペルソナを読んで承認する。書き換わったら未承認に戻る
- `v1-read` [P0] @solo-dev: v1 の台本のプロダクトも、移さずにそのまま今までどおり回せる
- `v1-migrate` [P1] @solo-dev: v1 の台本を v2 に移し、Sakka に v2 の形へ書き直してもらう
  - after: v1-read

### 見張りとデーモン（Kantoku）
- `watch-once` [P0] @solo-dev: アプリを開かずに見張りを 1 回走らせ、結果が根拠つきで残る
- `watch-rerun` [P0] @solo-dev: 2 回目からの見張りは、モデルを使わずに再実行だけで済む
  - after: watch-once
- `daemon-control` [P0] @solo-dev: デーモン 1 本を起動・停止・確認でき、定期の見張りがそこで走る
  - after: watch-once
- `watch-while-editing` [P1] @solo-dev: 見張り（先行調査と通し稽古を含む）の最中に作業中のフォルダを変えても、結果が捨てられない
  - after: watch-once
- `copy-link-build-only` [P1] @solo-dev: 見張りの写しに持ち込むのはビルドの置き場だけで、写しの中で書いたものが作業中のフォルダに漏れない
  - after: watch-while-editing, copy-build-no-stale
- `first-verify` [P1] @solo-dev: 初めて確かめるチェックは、強いモデルが手順を踏んでスクリプトを残す
  - after: watch-once
- `script-lint` [P1] @solo-dev: 強いモデルが書いた再実行用スクリプトはモデルなしの検査を通ってから使われ、書き方の落ちは製品の落ちと見分けられる
  - after: watch-rerun
- `agent-cannot-check` [P1] @solo-dev: 作業エージェントが自分で「通った」を付けた変更は取り込まれない
  - after: watch-once
- `watch-on-linux` [P1] @solo-dev: コードのある Linux の機械でも、画面なしで見張りを走らせる
  - risk: real-device
  - after: spike:headless-linux, watch-once, linux-ci-pass
- `kantoku-ci-test` [P1] @solo-dev: Kantoku の CI に 3 つのクレートのテストを Linux で回す手順が入り、手元でも同じテストが通る
  - risk: third-party-app
  - after: spike:headless-linux
- `linux-leftover-check` [P1] @solo-dev: Linux でも、裏にプロセスを残さないスクリプトが「残した」と言われず、初めての確かめが置かれる
  - risk: third-party-app
  - after: spike:headless-linux, kantoku-ci-test
- `kantoku-test-no-git-name` [P1] @solo-dev: Kantoku のテストが、git の名義を設定していない機械（CI の Linux など）でも通る
  - risk: third-party-app
  - after: spike:headless-linux, kantoku-ci-test
- `sakka-writing-mark` [P1] @solo-dev: Sakka が台本を書いているあいだ、プロジェクトに書いている印があり、書き終えると消える
  - after: sakka-busy-refuse
- `daemon-wait-sakka` [P1] @solo-dev: Sakka が台本を書いているあいだ、デーモンは次の修正ループを始めずに書き終えるのを待つ
  - after: daemon-auto-fix, sakka-writing-mark
- `status-sakka-writing` [P1] @solo-dev: 様子を見るで、Sakka が台本を書いている最中のプロジェクトが分かる
  - after: gekidan-status, sakka-writing-mark
- `script-reject-keep-draft` [P1] @solo-dev: 置かれなかった再実行用スクリプトの下書きが残り、どの行が検査に当たったかが見張りの出力で分かる
  - after: script-lint
- `script-path-after-var` [P1] @solo-dev: 一時フォルダの下に作った home などのフォルダが、ホームディレクトリの絶対パスと取り違えられない
  - after: script-lint
- `script-path-retry` [P1] @solo-dev: 絶対パスで置かれなかったスクリプトは、当たった行を伝えて同じ見張りの中で書き直させる
  - after: script-reject-keep-draft
- `fix-unplaced-not-failed` [P1] @solo-dev: スクリプトが置かれず確かめられなかった回は、判定とデーモンの知らせで「落ちた」と分けて言われる
  - after: script-path-retry, daemon-auto-fix
- `decision-merge-baseline` [P1] @solo-dev: ページの判断で dev に入れた直しのあと、次の回が前の回で通ったチェックで判断待ちにならない
  - after: daemon-auto-merge, fix-hints-new-and-inline
- `script-start-busy-retry` [P1] @solo-dev: 書いたばかりの再実行用スクリプトの起動が Linux で一時的に断られても、待ってやり直し、書き直しが増えない
  - risk: third-party-app
  - after: spike:headless-linux, script-lint
- `readme-ci-badge` [P1] @solo-dev: 4 つのリポジトリの README の先頭で、公開した main の CI の結果を印で見る
  - risk: third-party-app
  - after: spike:headless-linux
- `ci-result-record` [P1] @solo-dev: CI の run を根拠にした結果が、人の確認と見分けがつく形で run の URL つきで残る
- `ci-record-pin` [P1] @solo-dev: Kantoku と Sakka が CI の記録の入った Daihon を指し、CI の記録のある台本を今までどおり読む
  - after: ci-result-record
- `linux-ci-pass` [P1] @solo-dev: push したあと、3 つの CI が Linux でビルドとテストまで通ったのを、README の印でも見る
  - risk: third-party-app
  - after: spike:headless-linux, kantoku-ci-test, linux-leftover-check, kantoku-test-no-git-name, script-start-busy-retry, readme-ci-badge, ci-result-record, ci-record-pin
- `script-os-rule` [P2] @solo-dev: 見張りの強いモデルが書く再実行用スクリプトに、OS に依存するコマンドが入り込まない
  - after: first-verify
- `skill-os-rule` [P2] @solo-dev: Sakka が書くチェックの文に、OS に依存するコマンドが入り込まない
  - after: write-script
- `own-scripts-no-mac-tools` [P2] @solo-dev: Gekidan 自身の台本のチェックの文とスクリプトから macOS 専用の道具が外れ、要る所は別の OS で抜ける
  - after: script-os-rule, skill-os-rule
- `portable-scripts` [P2] @solo-dev: Gekidan 自身の台本の再実行用スクリプトが、macOS 専用のコマンドなしで Linux でも回る
  - after: script-os-rule, skill-os-rule, own-scripts-no-mac-tools
- `own-check-gekidan-target` [P1] @solo-dev: Gekidan 自身の台本を見張り直しても、gekidan をビルドするチェックが手元の実行ファイルを上書きしない
  - after: copy-link-build-only, gekidan-build-info
- `own-ci-watch` [P2] @solo-dev: Gekidan の CI が macOS で自分の台本をモデルなしで見張り、README の印で分かる
  - risk: third-party-app
  - after: spike:own-script-macos-ci
- `own-ci-linux` [P2] @solo-dev: Gekidan の CI に Linux の job が足され、自分の台本を Linux でもモデルなしで見張る
  - risk: third-party-app
  - after: spike:headless-linux, own-ci-watch, portable-scripts
- `own-script-anywhere` [P2] @solo-dev: Gekidan 自身の台本の確認が、~/Gekidan 以外に置いた clone や作業場所でも、ぶつからずに回る

### 修正ループ（Kantoku）
- `recheck-before-merge` [P1] @solo-dev: 修正ループの最後に台本全体がモデルなしで見張り直され、merge してよいかが言い切られ、前からの落ちは順番待ちに入る
  - after: watch-rerun
- `recheck-base-merged` [P1] @solo-dev: merge していない修正ループのあとに次を回しても、前の回が壊したチェックは「前から落ちていた」に数えられない
  - after: recheck-before-merge
- `rerun-before-done` [P1] @solo-dev: 開発役が「終わった」と言う前に担当シナリオの再実行を自分で走らせ、見張りの待ちが減る
  - after: watch-rerun
- `fix-in-parallel` [P1] @solo-dev: 関係のないシナリオの修正ループを別々の作業場所で同時に回し、merge は 1 本ずつ入る
  - after: watch-while-editing, own-script-anywhere
- `fix-stop-on-script` [P1] @solo-dev: 開発役が台本の側の食い違いと報告したら修正ループはすぐ止まり、Sakka が仕分けたら戻る
  - after: recheck-before-merge
- `fix-stop-owner-return` [P2] @solo-dev: 台本の側の報告がオーナーに回るのは同じ食い違いの繰り返しだけで、判断待ちはページから順番待ちに戻せる
  - risk: multi-machine
  - after: spike:browser-view-access, fix-stop-on-script, view-choices-undo

### 台本を書く（Sakka）
- `write-script` [P1] @solo-dev: Sakka と対話して、新しいプロダクトの仕様・ペルソナ・シナリオ一覧を書く
- `review-changes` [P1] @solo-dev: Sakka が見せる今回の差分と、ペルソナとシナリオの 1 行だけを読む
  - after: write-script, script-diff
- `detail-soon` [P1] @solo-dev: 着手が近いシナリオだけ、Sakka に操作手順とチェックを書かせる
  - after: write-script
- `skill-in-agent` [P2] @solo-dev: いつものコーディングエージェントに Sakka のスキルを入れ、その中で対話して台本を書く
  - risk: third-party-app
  - after: spike:agent-skill-load, write-script
- `agent-context` [P1] @solo-dev: 作業エージェントに、担当シナリオの仕様と手順だけを渡して作らせる
- `sakka-auto-commit` [P1] @solo-dev: Sakka が書き終えて形式チェックが通るたび、台本の変更だけが自動で commit される
  - after: script-diff

### 判定モデル
- `judge-select` [P2] @solo-dev: 判定モデルが確かめ直すチェックを選び、自信がないときだけ強いモデルに回す
  - after: watch-rerun
- `judge-swap` [P2] @solo-dev: 判定モデルを設定で差し替え、同じ問いの判定ログで比べる
  - after: judge-select

### 難所と詰まり
- `spike-first` [P2] @solo-dev: リスクのあるシナリオは先行調査が先に回り、結果が出るまで着手されない
  - after: watch-once
- `spike-no-go` [P2] @solo-dev: 先行調査が不可なら、Sakka と代替案か見送りを決め、台本に残る
  - after: spike-first, write-script
- `spike-overdue` [P2] @solo-dev: 期限を過ぎた先行調査は、続けるか方式を変えるか縮めるかを聞かれる
  - after: spike-first
- `stuck-notify` [P2] @solo-dev: 詰まったら、1 画面で判断できる決まった形の知らせが届く
  - after: watch-once

### 人の確認
- `real-check-once` [P1] @solo-dev: 実機で 1 回確かめれば、人の確認と土台の確認と先行調査の残りの条件がまとめて済む
- `manual-batch` [P2] @solo-dev: 人の確認が要る項目が短いリストで 1 回だけ届き、結果を記録する
  - after: watch-once
- `foundation-check` [P2] @solo-dev: 土台になる項目は、先行調査で動いた時点で 1 回だけ実機で確かめる
  - after: manual-batch, spike-first
- `virtual-gap` [P2] @solo-dev: 仮想で通って実機で落ちたものが、仮想テストの穴として残る
  - after: manual-batch

### 通し稽古（Yakusha）
- `rehearsal` [P2] @solo-dev: auto が全部通ったら Yakusha が 1 回通し稽古をし、発見が Sakka に渡る
  - after: watch-rerun, persona-approve

### 画面
- `app-view` [P3] @solo-dev: Kantoku のアプリの画面で、v2 の台本と進み具合を見る
  - after: progress-status
- `tui-view` [P3] @solo-dev: Daihon の TUI で台本と進み具合を見て、実機で確かめた結果を記録する
  - after: progress-status
- `browser-view` [P2] @solo-dev: 別の Mac のブラウザで、自分がやることと台本の進み具合を読み、承認・人の確認・判断をその場で記録する
  - risk: multi-machine
  - after: spike:browser-view-access, script-diff, persona-approve
- `view-choices-undo` [P2] @solo-dev: ページの判断を選択肢のボタンでその場で決め、押しまちがえた記録は右上の知らせから取り消す
  - risk: multi-machine
  - after: spike:browser-view-access, browser-view, real-check-once
- `view-jump-to-todo` [P2] @solo-dev: シナリオの詳細の「あなた待ち」を押すと、一番上の「あなたがやること」のそのカードに飛ぶ
  - after: browser-view, real-check-once
- `view-change-summary` [P2] @solo-dev: 「前回見たときからの変更」で、手順を変えたシナリオを、何が変わったかの 1 行と件数で読む
  - after: browser-view, script-diff
- `view-ask` [P2] @solo-dev: ページの文を選んで聞くと、右下の小さな窓で別のエージェントが答え、続けて質問もできる
  - risk: multi-machine, third-party-app
  - after: spike:browser-view-access, spike:ask-agent-readonly, browser-view, view-choices-undo
- `app-separate-db` [P1] @solo-dev: Kantoku のアプリを、ふだんとは別のデータベースで起動して、画面が開くのを確かめる

### はじめて使う
- `quick-start` [P1] @solo-dev: 好きな場所に clone し、数行のコマンドで見本の台本を 1 回見張って、未完成の所で止まるのを見る
  - risk: third-party-app
  - after: spike:headless-linux
- `quick-start-ci` [P1] @solo-dev: push したあとの Gekidan の Linux の CI で、README の Quick start が通ったのを見る
  - risk: third-party-app
  - after: spike:headless-linux, quick-start
- `readme-english` [P1] @solo-dev: 4 つのリポジトリの README を英語で読んで、何ができて、どう始めて、どこまで確かめ済みかが分かる
  - after: quick-start
- `readme-own-project` [P1] @solo-dev: Gekidan の README で使い込んだ所とまだの所を読み、続けて自分のプロジェクトで使い始める
  - after: readme-english

### 公開の準備
- `license-dual` [P1] @solo-dev: 4 つのリポジトリを、使う人が MIT か Apache-2.0 を選べるライセンスで公開する
  - after: readme-english

### 公開のあとの手入れ
- `deps-vuln-bump` [P1] @solo-dev: 指摘された依存のクレート（lru・libsqlite3-sys）が直った版に上がり、今までどおり動く
- `yaml-crate-swap` [P1] @solo-dev: 台本を読む YAML の部品（serde_yml）が保守されている別の部品に替わり、台本は今までどおり読める
  - after: deps-vuln-bump
- `copy-build-no-stale` [P1] @solo-dev: 見張りの写しでビルドやテストを走らせても、写しが消えたあと作業中のフォルダの cargo test が落ちない
  - after: watch-while-editing
- `fix-cwd-and-next` [P1] @solo-dev: kantoku のコマンドを --root なしで今いるフォルダに打て、merge してよいのあと次の一手が出る
  - after: recheck-before-merge
- `watch-next-step` [P1] @solo-dev: 見張りの結果を中の仕組みの名前なしで読め、落ちたら次に打つコマンドが出る
  - after: watch-once
- `write-no-leftovers` [P1] @solo-dev: 新しいプロジェクトで台本を書くと .gitignore も一緒に commit され、スキルのフォルダの扱いが出る
  - after: sakka-auto-commit
- `fix-review-hints` [P1] @solo-dev: merge してよいの前に、直しの証拠でないチェックと、書き換えた既存の README やテストが出る
  - after: recheck-before-merge
- `fix-verify-pending` [P1] @solo-dev: 直して検証待ちのチェックは修正ループが先に確かめ、依存で飛ばした見張りは通っていない所と次の一手が出る
  - after: recheck-before-merge
- `watch-fail-reason` [P1] @solo-dev: 再実行用スクリプトが落ちた理由に、無関係な OK の行でなく失敗らしい行が出る
  - after: watch-rerun
- `view-example` [P1] @solo-dev: Quick start のあと、1 つのコマンドで見本の台本のページを見る
  - after: quick-start

### 判定を信じられるように（v0.1.0 のあと）
- `watch-copy-fresh-records` [P1] @solo-dev: 見張りの写しの中のチェックが同じ見張りの記録を読み、古い「落ちた」で誤って落ちない
  - after: watch-while-editing
- `fix-tool-fresh` [P1] @solo-dev: 修正ループが判定の前に道具の実行ファイルをいまのソースと中身で比べ、違えば merge しない
  - after: recheck-before-merge
- `tool-build-info` [P1] @solo-dev: daihon と sakka も、作ったときの commit とソースのハッシュを同じ形で出し、いまのソースと比べられる
- `fix-git-moves` [P1] @solo-dev: 開発役の作業のあいだに HEAD が動いた・stash が増減したことが、修正ループの締めに出る
  - after: recheck-before-merge
- `fix-hints-new-and-inline` [P1] @solo-dev: 締めの一覧で今回足した・変えたチェックに印が付き、ソースの中のテストの書き換えも出る
  - after: fix-review-hints
- `script-ng-line` [P1] @solo-dev: 強いモデルが書く再実行用スクリプトは、落ちたときに原因を NG: の行で出す
  - after: watch-fail-reason

### 別のプロジェクトで使い始める
- `summary-no-commit` [P1] @solo-dev: commit がまだ無いリポジトリでも、今回の差分が空の状態と比べて 1 回で出る
- `write-close-and-allow` [P1] @solo-dev: 対話中の人の記録は締めで注意されず、対話なしで回すとき許すコマンドが README で分かる
- `skill-ask-example` [P1] @solo-dev: Sakka のスキルの文が、選択肢を出せない問いには例を添え、最初に使う人と目的を聞くと言う
- `rust-version-true` [P1] @solo-dev: 宣言された Rust の版が実際に要る版と合い、README と CI の版も同じになる
  - risk: third-party-app
  - after: spike:headless-linux

### v0.1.1 の前に
- `sakka-agent-mark` [P1] @solo-dev: Sakka が起動したエージェントが人の確認や承認を打っても、人の記録にならない

### 次の版: Gekidan に頼むだけで進む
- `dev-everywhere` [P1] @solo-dev: 4 つのリポジトリとも dev で作業し、main は公開した状態のまま残る決まりにそろう
- `fix-files-across-commits` [P1] @solo-dev: 開発役が途中で commit しても、変えたファイルが修正ループの守りと締めに出て、前からの変更は混ざらない
  - after: fix-review-hints, fix-git-moves
- `script-keep-mark` [P1] @solo-dev: 再実行用スクリプトが作業エージェントの目印を自分で外す書き方は、検査で作り直しになる
  - after: script-lint, sakka-agent-mark
- `fix-verdict-unverified` [P1] @solo-dev: 名指ししたシナリオに検証待ちが残った修正ループは、merge してよいと言わない
  - after: recheck-before-merge, fix-verify-pending
- `sakka-in-agent` [P1] @solo-dev: ほかのエージェントが依頼を渡して Sakka を 1 回回し、書けた分と質問を決まった形で受け取る
  - after: sakka-agent-mark, sakka-auto-commit
- `sakka-answer` [P1] @solo-dev: Sakka から返った質問に答えを渡すと、前の問答を踏まえて台本の続きが書かれる
  - after: sakka-in-agent
- `gekidan-status` [P1] @solo-dev: いま進んでいることと自分待ち（承認・人の確認・判断・質問）を、プロジェクトをまたいで 1 か所で見る
  - after: sakka-in-agent, stuck-notify, manual-batch
- `fix-queue-reason` [P1] @solo-dev: 修正ループの順番待ちに入った理由が残り、作るとして入れたシナリオは落ちが無くても作り終わるまで消えない
- `fix-queue-request` [P1] @solo-dev: 作ってほしいシナリオを修正ループの順番待ちに入れ、並びと入った理由を見る
  - after: recheck-before-merge, fix-queue-reason
- `daemon-auto-fix` [P1] @solo-dev: デーモンが修正ループの順番待ちを、決めた上限の中で 1 本ずつ自動で回し、止まるべき所で止めて知らせる
  - after: daemon-control, fix-queue-request, fix-files-across-commits, script-keep-mark, fix-verdict-unverified
- `daemon-fix-rebuild` [P1] @solo-dev: 道具がいまのソースと違うと出たら、デーモンが 1 回だけ作り直して判定を出し直す
  - after: daemon-auto-fix, fix-tool-fresh
- `sakka-busy-refuse` [P1] @solo-dev: デーモンが修正ループを回しているあいだに Sakka を打つと、書き始めずに終わる見込みが出る
  - after: daemon-auto-fix
- `daemon-auto-merge` [P1] @solo-dev: 締めの一覧に何も出なかった直しはデーモンが dev に入れ、出たものはページで自分の判断を待つ
  - risk: multi-machine
  - after: spike:browser-view-access, daemon-auto-fix, daemon-fix-rebuild, fix-stop-owner-return, view-choices-undo, dev-everywhere
- `gekidan-ask` [P1] @solo-dev: やりたいことを文で頼むと、台本が書かれて開発の順番待ちに入り、足りない情報は質問で返る
  - after: gekidan-status, sakka-in-agent, fix-queue-request, daemon-auto-fix
- `gekidan-ask-hold` [P1] @solo-dev: デーモンが回しているあいだの頼みは断られずに預かられ、空いたら書かれる
  - after: gekidan-ask, sakka-busy-refuse
- `gekidan-answer` [P1] @solo-dev: 返ってきた質問に答えると台本の続きが書かれ、質問の残らないものが順番待ちに入る
  - after: gekidan-ask-hold, sakka-answer
- `gekidan-new-project` [P1] @solo-dev: 別のリポジトリに新しいプロジェクトを作って入口に登録し、頼むところから始める
  - after: gekidan-ask

### v0.2.0 の前に
- `fix-verdict-all-auto` [P1] @solo-dev: 名指ししたシナリオの自動のチェックが 1 つでも通らなければ、理由によらず merge しないと出る
  - after: fix-verdict-unverified
- `daemon-merge-all-auto` [P1] @solo-dev: デーモンが dev に入れるのは、担当のシナリオの自動のチェックが全部通っているときだけになる
  - after: daemon-auto-merge, fix-verdict-all-auto
- `inside-run-mark` [P1] @solo-dev: 目印を付けた秘書は頼めて、修正ループや Sakka の中から呼ばれたときだけ入口が断る
  - after: sakka-agent-mark, fix-queue-request, gekidan-answer, gekidan-new-project
- `answer-by-agent` [P1] @solo-dev: 秘書が答えた質問は目印の値つきの代理の答えで残り、様子を見るで読んで直せる
  - after: inside-run-mark, gekidan-status
- `script-keep-inside-mark` [P1] @solo-dev: 再実行用スクリプトが中から呼ばれた印を外す書き方も、検査で作り直しになる
  - after: script-keep-mark, inside-run-mark
- `script-mark-reset` [P1] @solo-dev: 印を外す再実行用スクリプトで付いた「通った」は、当てにせず検証待ちに戻る
  - after: script-keep-inside-mark
- `gekidan-ci` [P1] @solo-dev: Gekidan の CI が入口の gekidan もビルドしてテストし、Quick start は変わらない
  - risk: third-party-app
  - after: spike:headless-linux, gekidan-status
- `gekidan-build-info` [P1] @solo-dev: 入口の gekidan もビルドの情報を出し、修正ループの道具の比べに入る
  - after: tool-build-info, fix-tool-fresh
- `gekidan-test-steady` [P1] @solo-dev: 入口の gekidan のテストが Linux でもたまに落ちず、CI が偶然で赤くならない
  - risk: third-party-app
  - after: spike:headless-linux, gekidan-ci

### 本物での試しのあと（v0.2.0 の前に）
- `proxy-answer-choice` [P1] @solo-dev: 様子を見るで、代理の答えは選んだ中身まで読め、頼んで足した行は答える前の回の分も消えない
  - after: answer-by-agent
- `enqueue-check` [P1] @solo-dev: シナリオを順番待ちに入れられるかを、入れずに理由つきで確かめる
  - after: fix-queue-request, inside-run-mark
- `status-enqueue-ready` [P1] @solo-dev: 様子を見るに、いま順番待ちに入れられる行が、入れるコマンドつきで出る
  - after: enqueue-check, proxy-answer-choice, gekidan-answer

### tag の前に README を足す
- `readme-tag-notes` [P1] @solo-dev: README で、12/7 の試しでやったこととまだ見ていないこと、承認の記録の commit と承認し直しを読む
  - after: readme-own-project, gekidan-new-project

### tag の前に serde_json と README を直す
- `serde-json-bump` [P1] @solo-dev: Daihon と入口の gekidan の serde_json が指摘の直った版に上がり、今までどおり動く
- `serde-json-pin` [P1] @solo-dev: Kantoku と Sakka の serde_json も直った版になり、上げたあとの Daihon の commit を指す
- `readme-ci-facts` [P1] @solo-dev: README のまだ確かめていない所で、Linux の CI が確かめる範囲をリポジトリごとに読み、時間の上限の所もまだと分かる
  - after: readme-tag-notes, kantoku-ci-test

### v0.2.0 のあと
- `cli-usage-limit` [P2] @solo-dev: 本物の開発役が使用量の上限に当たると、デーモンが止まって「使用量の上限」と知らせる
  - risk: third-party-app
  - after: spike:cli-usage-limit-exit, daemon-auto-fix
- `persona-keep-approved` [P1] @solo-dev: 秘書に機能を頼んでも承認済みのペルソナは書き換わらず、変えたいときは質問で返る
  - after: sakka-in-agent, persona-approve
- `gekidan-outside-source` [P1] @solo-dev: 外の場所で作られた gekidan は、修正ループの締めで黙って外れず「比べられない」と出る
  - after: gekidan-build-info
- `enqueue-when-ready` [P1] @solo-dev: 頼んで足した行は、承認や依存先が済むと、だれもコマンドを打たなくても順番待ちに入る
  - after: status-enqueue-ready, gekidan-ask-hold
- `approve-commit` [P1] @solo-dev: 設定で有効にしたプロジェクトでは、ペルソナを承認するとその場で承認の記録だけが commit される
  - after: persona-approve
- `new-approve-commit` [P1] @solo-dev: gekidan new で作ったプロジェクトでは承認の記録が自分で commit しなくても残り、README もそう読める
  - after: approve-commit, gekidan-new-project, readme-tag-notes
- `sakka-test-steady` [P1] @solo-dev: Sakka のテストがテストどうしの干渉でたまに落ちず、修正ループの判定や CI が偶然で赤くならない
  - after: sakka-auto-commit
- `worker-error-text` [P1] @solo-dev: 修正ループの記録に、開発役の CLI がエラーとして出した文が、返事の文とは別に残る
  - after: daemon-auto-fix
- `daemon-limit-any-exit` [P1] @solo-dev: 開発役の CLI がエラーとして上限の文を出せば、終了コードが 0 でもデーモンが使用量の上限で止まる
  - after: worker-error-text, daemon-auto-fix
- `script-env-i-keep-marks` [P1] @solo-dev: 2 つの印を引き継ぐ env -i の再実行用スクリプトは作り直しにならず、強いモデルもその形で書く
  - after: script-keep-inside-mark, script-mark-reset
- `skill-env-i-form` [P1] @solo-dev: Sakka が、きれいな環境で試すチェックの文を、2 つの印を引き継ぐ env -i の形で書く
  - after: script-env-i-keep-marks
- `stuck-once-until-triaged` [P1] @solo-dev: 落ち続けるシナリオの「止まっている」の発見は仕分けるまで増えず、抑えたことは見張りの出力に 1 行出る
  - after: stuck-notify, fix-stop-on-script
- `originals-one-place` [P1] @solo-dev: 試験台が変わったかの見分けを Kantoku と Daihon が同じ部品で行い、変わっていないのに検証待ちと出ない
  - after: stale-on-testbed
- `spike-run-commit` [P1] @solo-dev: 設定で有効にしたプロジェクトでは、先行調査を回すとその結果と試作の箱だけがその場で commit される
  - after: spike-first, approve-commit, daemon-auto-fix
- `new-spike-commit` [P1] @solo-dev: gekidan new で作ったプロジェクトでは先行調査の結果が自分で commit しなくても残り、デーモンが待たない
  - after: spike-run-commit, new-approve-commit
- `status-spike-decisions` [P2] @solo-dev: 様子を見るの判断に、先行調査の不可・条件つき可・期限切れも並ぶ
  - after: gekidan-status
- `brief-changed-ids` [P2] @solo-dev: Sakka を 1 回回した結果に、足した・変えたシナリオの id が並び、呼んだ側が拾える
  - after: sakka-in-agent
- `view-daemon-card-words` [P3] @solo-dev: ページのデーモンの判断待ちのカードが、詰まりの知らせでなく判断待ちと分かる言葉で出る
  - after: fix-stop-owner-return, view-choices-undo

### 日付が進んで落ちたもの（2026-12-10）
- `example-deadline-steady` [P0] @solo-dev: 日付が進んでも、見本の先行調査の期限切れで、道具のテストと台本のチェックが落ちない

### v0.2.1 を出す
- `yanked-crates-swap` [P1] @solo-dev: 取り下げられた版の依存（pin-project-lite・sha2・serde の 3 つ組）が入れ替わり、今までどおり動く
  - after: example-deadline-steady
- `daihon-version-up` [P1] @solo-dev: Daihon の版が 0.2.1 になり、版の表示でそれが分かる
- `gekidan-version-up` [P1] @solo-dev: 入口の gekidan の版も 0.2.1 になり、Daihon と同じ版が表示で分かる
- `ci-catch-failure` [P1] @solo-dev: 3 つの道具の CI が、ビルドやテストが落ちたら赤くなり、緑ならテストが通ったと読める
  - risk: third-party-app
  - after: spike:headless-linux
- `sakka-prompt-in-file` [P1] @solo-dev: Sakka が指示を小分けのファイルで渡し、Linux でも台本が大きくても、エージェントを起こせる
  - risk: third-party-app
  - after: spike:agent-read-prompt-file, spike:agent-read-split-prompt, ci-catch-failure
- `readme-v021-note` [P1] @solo-dev: README のいまの段階で、v0.2.0 のテストの日付の落ちと Linux の Sakka の不具合が、v0.2.1 で直ったと読む
  - after: example-deadline-steady, sakka-prompt-in-file
- `version-set-pin` [P1] @solo-dev: Kantoku と Sakka も 0.2.1 になり、同じ版の Daihon の commit に固定される

### 詰まったときの調べ役
- `stuck-same-reason` [P1] @solo-dev: 同じ行が前の回と同じ理由で入れられなかったら、デーモンの知らせに「同じ理由で 2 回め」と出る
  - after: fix-unplaced-not-failed
- `stuck-materials` [P1] @solo-dev: デーモンが行を止めると、調べるのに要る各回の記録の場所が、詰まりのカードにまとめて並ぶ
  - after: script-reject-keep-draft, fix-unplaced-not-failed, worker-error-text
- `investigate-command` [P1] @solo-dev: 止まった行を調べ役に渡すと、読むだけで原因を 4 つに仕分け、根拠と直す先が決まった型で返る
  - risk: third-party-app
  - after: spike:investigator-readonly, stuck-materials
- `daemon-investigate` [P1] @solo-dev: デーモンが行を止めると調べ役が回り、原因の仕分けがカードに付き、見立ての全文は手元に残る
  - risk: third-party-app
  - after: spike:investigator-readonly, investigate-command, stuck-same-reason, daemon-auto-fix
- `stuck-cause-repeat` [P2] @solo-dev: 詰まりの原因の仕分けが記録に残り、同じ種類が続くとカードと一覧で分かる
  - after: daemon-investigate
- `investigate-card-text` [P2] @solo-dev: CLAUDE.md の扱いを確かめたあと、調べ役の見立てと頼む文の案も詰まりのカードで読める
  - risk: third-party-app
  - after: spike:investigator-user-memory, daemon-investigate
- `investigate-multi` [P2] @solo-dev: 設定したエージェントが同じ材料を別々に調べ、見立てが一致すれば採用、割れたら違いが並ぶ
  - risk: third-party-app
  - after: spike:investigator-multi-agent, investigate-command, daemon-investigate
  - tags: エージェントごとの先行調査のあと
- `investigate-rebuttal` [P2] @solo-dev: 見立てが割れたとき、互いの見立てを読んで反論か取り下げを書く回を 1 回だけ足せる
  - risk: third-party-app
  - after: spike:investigator-multi-agent, investigate-multi
  - tags: エージェントごとの先行調査のあと

### v0.2.1 のあと
- `readme-linux-ci-passed` [P1] @solo-dev: README のまだ確かめていない所で、3 つの道具が CI の Linux でテストまで通ったと根拠つきで読む
  - after: linux-ci-pass
- `gekidan-answer-stdin` [P1] @solo-dev: 答えの文を標準入力で渡して質問に答えられ、文の中の記号や引用符を気にしなくてよい
  - after: gekidan-answer, answer-by-agent
- `spike-undecided-keep-box` [P2] @solo-dev: 先行調査が「決められず」で終わっても試作の箱が残り、箱を見て自分で記録するやり方が出る
  - after: spike-run-commit, watch-while-editing

### 順 8
- `worker-confine-project` [P1] @solo-dev: 開発役と先行調査のモデルが、起動の指定でプロジェクトのフォルダの中に閉じ込められ、外を読めない
  - risk: third-party-app
  - after: spike:agent-confine-project
- `kantoku-prompt-not-arg` [P1] @solo-dev: 修正ループや見張りの頼みが大きくなっても、Linux でも Kantoku が組み込みのエージェントを起こせる
  - risk: third-party-app
  - after: spike:kantoku-agent-prompt-input, sakka-prompt-in-file, ci-catch-failure
- `fix-tool-unknown-blocks` [P1] @solo-dev: 道具をいまのソースと比べられないときも、修正ループは merge しないと出し、作り直してから出し直す
  - after: fix-verdict-all-auto, daemon-fix-rebuild
- `stuck-id-steady` [P2] @solo-dev: 落ち続ける行の詰まりの知らせが見張りのたびに新しく数えられず、修正ループの見張り直しにも抑えた 1 行が出る
  - after: stuck-once-until-triaged
- `daemon-merge-doc-edits` [P1] @solo-dev: 開発役が前からある文書を変えただけの直しは、デーモンが自分の判断を待たずに dev に入れ、あとで差分を読める
  - after: daemon-auto-merge, daemon-merge-all-auto

### 直しを並べて回す（2026-12-11 の夜）
- `gekidan-cancel` [P1] @solo-dev: 入口に頼んだことを、修正ループが回り始める前なら、問答の id を指して取り消せる
  - after: enqueue-when-ready, gekidan-answer-stdin
- `auto-fix-branches-merge` [P1] @solo-dev: 同じ dev から作った直しが何本たまっても、製品のファイルがぶつからなければ、順に dev に入る
  - after: daemon-merge-doc-edits
- `daemon-parallel` [P1] @solo-dev: デーモンが、互いに待ち合わない行の修正ループを、行ごとの作業場所で決めた本数まで同時に回す
  - after: auto-fix-branches-merge, worker-confine-project
- `decision-merged-by-hand` [P1] @solo-dev: 手で dev に入れた直しや、仕分けてページから消えた判断待ちを、デーモンが自分で外す
  - after: auto-fix-branches-merge

### 入口の入れ方をプロジェクトごとに（2026-12-12）
- `project-no-enqueue` [P1] @solo-dev: プロジェクトごとに入口が順番待ちに入れないと選べ、入れなかった行と入れるコマンドが返る
  - after: gekidan-cancel, enqueue-when-ready, gekidan-ask-hold

## 見送り
- `yakusha-app` [P2] @solo-dev: Yakusha を独立したアプリとして使う
  - reason: 見張り役のモードで足りる。モードをあとでアプリに切り出すのは簡単だが、作ったアプリを畳むのは手間がかかる（設計メモ 2 章）
- `judge-service` [P2] @solo-dev: 外部の判定サービス（Jev など）に登録して判定を任せる
  - reason: 外部への登録と送信をしない決まり。差し替え口と判定ログで比べてから決める（設計メモ 5.4。judge-swap で外部コマンドとしては差し込める）
- `sakka-app` [P2] @solo-dev: Sakka を作り込んだ専用のアプリで台本を書く
  - reason: 粒度が合うか分かる前に作り込むと捨てる量が増える。まずスキルと CLI で確かめる（設計メモ 2 章）
- `notify-external` [P2] @solo-dev: 詰まりの知らせを、外部の通知サービスやチャットに送る
  - reason: 外部への送信をしない決まり。試験用の出力先（ファイル）で知らせの形を固めてから、出力先を足す
- `daihon-watch` [P3] @solo-dev: Daihon 単体で、見張りやデーモンを動かす
  - reason: 見張りとデーモンは Kantoku に一本化した。入口を 1 つにして実装の二重化を防ぐ（設計メモ 4 章・8 章）
- `daihon-register` [P3] @solo-dev: Daihon の登録画面で、シナリオを手で 1 本ずつ登録する
  - reason: 台本は量が多いので Sakka が書く。登録とト書き作成は Sakka へ移す（設計メモ 2 章・4 章）

## メモ
- 2026-12-03: 先行調査 headless-linux は、実機の Ubuntu ではなく GitHub Actions の Linux（ubuntu-latest）で確かめる形に変えた（オーナー）。そのため watch-on-linux の `real-device` は headless-linux では確かめない。実機の Ubuntu での確認は watch-on-linux に着手するときに行う。
- linux-ci-pass の `third-party-app` は、CI を GitHub Actions に頼るため。先行調査は headless-linux を共有する。linux-ci-pass は、オーナーが Linux で落ちる所を watch-on-linux まで待たずに直すために足した。
- daemon-auto-fix は、使用量の上限の決め方と一緒に次の段で作る（オーナー）。詳細はまだ書かない。上限はプロダクトが守る設定で、速さや容量の目標ではないので `numeric-target` は立てない（Sakka の仮決め）。→ 2026-12-06（夕）に詳細を書いた（メモの「次の版」）。
- 2026-12-03: watch-on-linux を linux-ci-pass のあとに縛った（オーナー）。Linux で落ちる所を CI で直してから実機の Ubuntu に進むため。
- portable-scripts と own-ci-watch は P2（毎日の使い方には要らないが、OSS として公開するときに要る。Sakka の案）。portable-scripts はリスクフラグの条件に当たらない（Linux の機械も GitHub Actions も使わず、スクリプトの文字列と手元の macOS の見張りで確かめる）。own-ci-watch の `third-party-app` は GitHub Actions の macOS に頼るため。
- 2026-12-03（オーナーの回答。とりまとめ役のお勧めどおり）: portable-scripts と own-ci-watch は after で縛らない（作る順だけ portable-scripts が先）。
- own-ci-linux: オーナーの「own-ci-watch に ubuntu の job をあとで足す」を、own-ci-watch が macOS だけで先に通れるよう、別の行にして after で own-ci-watch に縛った。`third-party-app` は GitHub Actions の Linux に頼るため。先行調査は、GitHub Actions の Linux で kantoku の見張りが回ることを確かめた headless-linux を共有する（Gekidan 自身の台本が Linux で回るかは、portable-scripts と、この行の詳細で確かめる）。P2 は own-ci-watch と同じ（Sakka の案）。
  - 2026-12-03（オーナーの回答。とりまとめ役のお勧めどおり）: ubuntu の job は別の行 own-ci-linux のままにする。own-ci-linux は portable-scripts のあとにも縛る（Sakka の読み: Gekidan 自身の台本のスクリプトが Linux で回るようになってから Linux の job を足す）。
- quick-start: オーナーが決めた作業の順の 3 段目「最初の 10 分の体験」（Gekidan のセットアップのスクリプト 1 本と、モデルを使わずに試せる見本で、clone から見本の台本の見張りを 1 回回すまでが数行のコマンドで終わる）。見本の試験台は、既定では未完成の所（`handoff` と `watch`）があり、見張りがそこを見つけて止まるのを見せるのが役目（オーナー）。
  - **この段で、`~/Gekidan` という置き場所の前提を必ず外す**（オーナー）。外すのは、Gekidan 自身の台本のチェックの文と再実行用スクリプトの `~/Gekidan`・`$HOME/Gekidan`、道具の置き場所 `~/Gekidan/.tools/bin`、CI でそこにリンクを張っている所（own-ci-watch の仮決め）。行の説明の「好きな場所に clone し」がこれを指す。
  - 詳細は、dev を main に入れる段のあと、着手が近くなってから書く。チェックの文を書き直すと多くのチェックが検証待ちに戻るので、そのときにまとめて確かめ直す。
  - P1 は、OSS として使い始める人にはこれが入口になるため（Sakka の案）。リスクフラグの条件にはどれも当たらない（数行で終わることは目標だが、時間の数値の目標は決めていない。決めたら `numeric-target` を立てる）。
  - 2026-12-04（昼）: 公開の線の条件 2（オーナー「Mac と、Linux の CI の両方で確かめる」）のため、詳細を `scenarios/quick-start.md` に書いた。上の「dev を main に入れる段のあと」「チェックの文を書き直すと多くのチェックが検証待ちに戻る」は、このときまでのこと。
    - Linux の CI で確かめるので `third-party-app` を立て、先行調査 headless-linux（可）を共有した。上の「どれにも当たらない」は、このときまでのこと。
    - 範囲を分けた（とりまとめ役の代理回答。オーナーの言葉ではない）: quick-start は、見本の台本と道具が置き場所によらず動くこと（道具の置き場所 `~/Gekidan/.tools/bin` に頼らないことを含む）まで。Gekidan 自身の台本のチェックの文と再実行用スクリプトから `~/Gekidan` を外すこと、CI でリンクを張っている所（own-ci-watch の仮決め）は、新しい行 own-script-anywhere に移した。上のオーナーの「必ず外す」は消していない。分け方をオーナーに確かめる。
    - 2026-12-04（昼の見直し。とりまとめ役の依頼と代理回答による）: `origin/main` を読むチェック 2 つは、修正ループの中では push の前なので通らず、quick-start が門を通れなかった。CI の設定の確認は作業中のフォルダのファイルを読む形に直して quick-start に残し、push のあとでしか分からない確認は新しい行 quick-start-ci に分けた（くわしくは各詳細のメモ）。
- 公開の線（2026-12-04 昼。オーナー）: 「ここまでできたら、Daihon と Kantoku の dev を main に入れて、公開を案内します」。
  1. browser-view と view-choices-undo の人の確認が通っている（済み）。
  2. 好きな場所に clone して、数行のコマンドで見本の台本を 1 回見張れる。Mac と、Linux の CI の両方で確かめる → quick-start（Mac と CI の設定）と quick-start-ci（push したあとの Linux の CI の run）。
  3. README が英語を主にして読める（4 つのリポジトリ）→ readme-english。
  4. Kantoku のアプリを、ふだんとは別のデータベースで起動して、画面が開くことをオーナーが確かめる → app-separate-db。
  5. v1 の台本のプロジェクトで、`daihon status` が今までどおり動く → v1-read（通っている）。v1-read の s1-c2・s1-c3 が、v1 の見本（`Daihon/examples`）で `daihon status` と `--json` の中身を見ていて、s1-c1 が実物の v1 のプロジェクト（Kantoku）を形式チェックしているので、足りると見た（Sakka の読み）。実物の v1 のプロジェクトでも `daihon status` を確かめるなら、v1-read に足さず（「通った」でなくなるため）、別の小さな行にする。
  - 線の外に出す候補（Sakka の案。オーナーが決めるまで行はそのまま）: 12/4 朝の並びのうち 5 つの条件に要らないもの = stale-on-testbed、linux-ci-pass（r7 の README の一文は readme-english でも入れる。Linux の CI での確認は quick-start が Gekidan の CI で行う）、watch-on-linux、portable-scripts、own-ci-watch、own-ci-linux、daemon-auto-fix、view-ask（オーナーがすでに線のあとと言った）。fix-in-parallel と own-script-anywhere はオーナーが見積もりを見て決める（とりまとめ役のお勧めは線の外）。recheck-base-merged・copy-link-build-only・fix-stop-owner-return の時期は、とりまとめ役がオーナーに聞いている。
  - 線の外に出すと決まったら、出した行は消さずに残し（GitHub の Issue に積むのは行の外の話）、先行調査の期限（own-script-macos-ci は 12/10、agent-skill-load は 12/16）を延ばすかを決める。今回は期限を変えていない。
  - 2026-12-04（夕。オーナー）: 「線の外の表は、そのままで OK です。戻すものはありません。」上の候補はどれも線の外（公開のあと）。fix-in-parallel も線の外に出した（オーナー）。own-script-anywhere は fix-in-parallel の土台なので、一緒に公開のあと（Sakka の読み）。recheck-base-merged・copy-link-build-only・fix-stop-owner-return は「3 つとも、公開のあとで作って OK です」（オーナー）。行はどれも消さずに残した。
  - 2026-12-04（夕。オーナー「先行調査の期限は、案のとおり Sakka に延ばしてもらってください」）: own-script-macos-ci（12/10）と agent-skill-load（12/16）の期限を、ask-agent-readonly と同じ 2027-01-08 に延ばした（日付はとりまとめ役の代理回答。どちらも線の外に回るため）。公開の線が終わる見込みの日が決まったら、3 つまとめて直す。問いと合格条件は変えていない（記録した結果は無く、定義も変わらない）。
  - 2026-12-04（夕。オーナー）: 条件 5 は「v1-read の通過で足ります」。上の Sakka の読みのとおりで、別の小さな行は足さない。
  - 2026-12-04（夕。オーナー）: 線の中に readme-own-project を足した（Project status を台本の状態の事実に合わせて具体的にすることと、Quick start の次の「自分のプロジェクトで使い始める」節）。公開を案内する前に作る。dev を main に入れるのは、これを待たなくてよい。
  - 2026-12-04（夕。オーナー）: 仮決め 5 つ（一覧の行のリンクは開かずに飛ぶだけ／Quick start の「数行」は 5 行以内／README に確かめ済みの範囲を正直に書く／push のあとの CI の確認は quick-start-ci に分ける／アプリの確認は `npm run tauri dev` で起動する）は、そのままでよい。
  - 台本の外に積むもの（オーナーが Issue でよいとしたもの。この台本には書かない）: 道具の出す文を英語にすること、`kantoku watch --ignore-dependencies`（開発役が要件の外に足した口）を台本に後追いで足すこと。
- originals-one-place（2026-12-08。とりまとめ役の代理の答え。オーナーの言葉ではない）: stale-on-testbed の修正ループで、開発役は Kantoku と Sakka の指す Daihon の commit（`rev`）を動かせないので、原本の場所の指紋を作る所を Kantoku の側にも書いた（`Kantoku/crates/kantoku-core/src/watch/originals.rs`。形は `daihon_core::originals` と同じ。Kantoku に `sha2` の依存が足された。とりまとめ役が確かめた事実）。同じ形を 2 か所で持つと、ずれたときに、変わっていないのに検証待ちと出る、またはその逆が起きる。この行では、Kantoku と Sakka の `rev` を stale-on-testbed を入れたあとの Daihon の commit に指し直し、Kantoku の見張りが指紋を作る所を `daihon_core::originals` から使って、Kantoku の側の同じ形のコードを無くす。
  - 作るのは stale-on-testbed が Daihon の dev に入って push され、CI が通ったあと（after で縛った。`rev` は push 済みの commit しか指せないため。daihon-version-up と version-set-pin を 2 本に分けたのと同じ理由）。2 つの `rev` は同じにする（version-set-pin を壊さない）。
  - P1 と置き場所（stuck-once-until-triaged のすぐあと、順の 7 の残りの行より前）は代理の答えのお勧めのまま。行の説明はオーナーが読む言葉にして、`rev` の指し直しは書かなかった（Sakka の判断）。
  - リスクフラグの条件にはどれも当たらない（Daihon・Kantoku・Sakka のコードと手元の git だけ。version-set-pin と同じ）。詳細は、着手が近くなってから書く。
- readme-english・app-separate-db: 2026-12-04（昼）。公開の線の条件 3・4 のために足し、詳細も書いた。くわしくは各詳細のメモ。どちらもリスクフラグの条件に当たらない。P1 は公開の線の条件のため（Sakka の案）。readme-english は linux-ci-pass の r7（アプリは macOS のみ、見張りと CLI は Linux でも動く）を同じ文で受け持つ。
- readme-own-project: 2026-12-04（夕）。オーナーの答えのうち、Gekidan の README の 2 つの直し（Project status を具体的にする、Quick start の次に「自分のプロジェクトで使い始める」節を足す）を、修正ループ 1 本で作れるように 1 行にまとめた。readme-english は全部のチェックが通っているので、そこに足さず、定義も変えなかった（Sakka の判断。入れ方は任せる、とのとりまとめ役の依頼）。リスクフラグの条件にはどれも当たらない。P1 は公開の案内の前に要るため（Sakka の案）。くわしくは詳細のメモ。
- recheck-base-merged・copy-link-build-only・fix-stop-owner-return: 2026-12-04（昼）。朝の報告でオーナーが「お勧めどおり」とした 3 つ（修正ループの判定の穴、写しのリンクを絞る、fix-stop-on-script の 2 つ）。recheck-before-merge・watch-while-editing・fix-stop-on-script は全部のチェックが通っているので、そこに足さず（足すと「通った」でなくなる）、定義も変えずに、別の小さなシナリオにした（view-jump-to-todo と同じ扱い。Sakka の判断。入れ方は任せる、とのとりまとめ役の依頼）。詳細も書いた。fix-stop-owner-return の `multi-machine` は、Air のブラウザからページのボタンを押すため（view-choices-undo と同じ。先行調査は browser-view-access を共有）。ほかの 2 本はリスクフラグの条件に当たらない。P1・P1・P2 の理由は各詳細のメモ。
- own-script-anywhere: 2026-12-04（昼）。オーナーの fix-in-parallel の答え (3)「quick-start のうち ~/Gekidan の前提を外す部分を、fix-in-parallel の前に作ってください」のうち、Gekidan 自身の台本の分を受ける行（quick-start との分け方は quick-start のメモ）。fix-in-parallel を after でこの行に縛った（2 つの作業場所でスクリプトが重なっても動くことが、並べて回す前提のため）。詳細はまだ書かない（fix-in-parallel を線の中に残すかを、オーナーが見積もりを見て決める）。
  - 数（12/4 昼。とりまとめ役が確かめた事実）: 自動のチェック 320 個のうち 207 個が通っていて、そのうち 124 個が文の中に `~/Gekidan` を含む（製品のファイルや実行ファイル・`--root` を指すもの 14、見本を `~/Gekidan/Daihon/examples` から写すもの 78、作業用フォルダだけのもの 32）。文を全部書き換えると 124 個が検証待ちに戻り、強いモデルの確かめ直しは 3〜4 時間（1 個あたり中央値 79 秒、平均 121 秒）。ポートはどれも 1 つのシナリオの中だけで使われ、作業用フォルダの名前が 2 つのシナリオで重なるのは 2 組（`try-rerun`、`fake-bin`）。
  - 要件の案（詳細を書くときに r として移す）: Gekidan 自身の台本のチェックの文と再実行用スクリプトが、`~/Gekidan`・`$HOME/Gekidan` を直接指さず、リポジトリのルート（再実行用スクリプトのカレントディレクトリ）から辿る。道具の実行ファイルは、決まった置き場所ではなく、PATH かルートからの場所で決める。同じスクリプトが 2 つの作業場所で同時に走っても、ぶつからない（置き場所・作業用フォルダ・ポート）。ポートと作業用フォルダは、台本全体の見張り直しだけを 1 本ずつにすれば（約 4 分）直さずに済むなら、安いほうでよい（オーナー）。
  - 12/4 昼に書いた新しいチェック（quick-start・readme-english・app-separate-db の自動の確認、recheck-base-merged・copy-link-build-only・fix-stop-owner-return）は、はじめから `~/Gekidan` を文に書かず、ルートからの場所で書いた（書き換えの数を増やさないため。Sakka の判断）。
  - P2 は、自分のプロダクトに Gekidan を使うだけなら要らず、fix-in-parallel と、ほかの人が Gekidan 自身の台本を回すときに要るため（Sakka の案）。リスクフラグの条件にはどれも当たらない（スクリプトの文字列と手元の見張りで確かめる）。
  - 2026-12-04（夕。オーナー）: fix-in-parallel と一緒に線の外（公開のあと）。作るときは、オーナーが選んだ B の形（書き換えは 14 個だけ、残りは Kantoku が作業場所ごとに置き場を差し替える）にする。全部を書き換える A は portable-scripts と一緒にやる（くわしくは fix-in-parallel のメモ）。
  - 2026-12-12（21 時台。Sakka の仮決め。オーナーの確認待ち）: own-scripts-no-mac-tools で browser-view の置き場所の前提を外したとき、道具を探してホームの下の Gekidan の `.tools/bin` を PATH に足す所（browser-view の再実行用スクリプト 24 個。強いモデルが作り直すたびに書く）は、この行に回した。この行の詳細を書くときに、道具の探し方（スクリプトは PATH を使うだけにして Kantoku が作業場所の道具を PATH に置くのか、見張りの頼みの文の「スクリプトの決まり」に決まった置き場所を指さない項目を足すのか）を決める。数えるときは `${HOME}/Gekidan` の波かっこの書き方も数える（12/11 の数えはこれを落としていた）。
- stale-on-testbed: オーナーの改善点（2026-12-03）。stale-on-edit に足さず別の行にしたのは、stale-on-edit の 1 行が「Sakka が手順を書き換えた」ときだけを言っていて、通過済みの P0 にチェックを足すと「通った」でなくなるため（Sakka の案）。
  - after: rerun-before-done は、原本の場所（試験台・見本の原本を置く場所）の決め方を rerun-before-done の r7 で作り、それを使うため（作る順の縛りだけではない）。
  - P1 は rerun-before-done と同じ（「通った」が当てになることは毎日の使い方に要る。Sakka の案）。リスクフラグの条件にはどれも当たらない（入力の変化で以前の結果を捨てる仕組みは、ビルドやテストの結果を貯めておく道具にある）。
- watch-while-editing: オーナーの改善点（2026-12-03）。「見張りの最中はリポジトリを変えられない（変えると結果が捨てられる）」せいで、作業が何度も待ちになった。見張りを commit を写した別の場所（worktree など）で走らせ、作業中のフォルダを変えても結果が捨てられない形にする（オーナー）。改善点の一覧にはまだ行が無かったので、新しい行にした。
  - いまの見張りは、強いモデルにチェックを確かめさせる前後でリポジトリの変更を比べ、変わっていたら誰が変えたかを見分けずに、そのチェックの結果を捨てる（とりまとめ役が確かめた事実）。12/2〜12/3 には、とりまとめ役が報告のファイルを追記して `browser-view` の `s1-c1` が、オーナーが `daihon check` で人の確認を記録して `sakka-auto-commit` の `s4-c2` が、それぞれ捨てられてエラーになった。とりまとめ役は見張りと修正ループのあいだ（1 回 5〜40 分）、決まりの文の直しも、Sakka の回も、状態の commit も待ち、急ぎの直しでは動いている見張りを 3 回止めた。
  - チェックで確かめるのは「作業中のフォルダを変えても、見張りの結果が捨てられない」こと。どう作るか（worktree か、別の仕組みか）は作る側に任せる（とりまとめ役）。
  - 詳細を書くときに効いてくる、いまの作り（とりまとめ役）: 見張りは結果（状態と再実行用スクリプト）を見張っているフォルダの台本の `state/` に書く。修正ループの開発役は commit せず、修正ループの見張り直しは commit していない作業中の変更を確かめている。Gekidan 自身の台本の再実行用スクリプトは、作業中のコードをビルドした `~/Gekidan/.tools/bin` の実行ファイルと、`$HOME/Gekidan` という置き場所を使う。人（`daihon check`、ページのボタン）と Sakka は、見張りの最中にも台本を書きうる。
  - P1 は、見張りの待ちが毎日の作業を止めるため（Sakka の案）。リスクフラグの条件にはどれも当たらない（作業中のフォルダと別の場所に写して確かめるのは、CI が checkout した写しでビルドやテストを回すのと同じ形で、前例がある。git に頼るのは、ほかの修正ループの行と同じく `third-party-app` に数えない）。
  - 詳細はまだ書かない（作る順が Kantoku の直し 3 つのあとのため）。先行調査（`kantoku spike run`）と通し稽古にも似た見張りがあり、12/3 には `kantoku spike run` が「試作の箱の外のファイルが変わりました」と誤って注意した。この行に含めるかは決めていない。
  - 2026-12-03（9 回目。オーナー、お勧めどおり）: 先行調査（`kantoku spike run`）と通し稽古の同じ見張りも、この行に含める。行の説明に書き足した。作る順は real-check-once と browser-view のすぐあと、linux-ci-pass の前（冒頭の 9 回目）。
  - 同じ回のオーナーの答え: 見張りと人の記録が重なったときは、記録の側（ページのボタンと `daihon check`）が書く瞬間だけ短いロックを取って断らない形にする（browser-view の r29）。見張りの側の「変わったチェックをやり直す」は、この行ができるまでは今のままでよい。12/3 に、記録と見張りが重なって見張りのチェックがエラーになった（記録は残った）ことが 3 回あるが、それはこの行で扱う。
  - 2026-12-04 未明: 詳細を `scenarios/watch-while-editing.md` に書いた（次に作るシナリオ。とりまとめ役の依頼）。上の「詳細はまだ書かない」は、このときまでのこと。12/3〜12/4 にできたもの（状態を書く瞬間だけのロック、書く前の読み直し、人の記録の控えと目印、修正ループの印）と、残っている見方（強いモデル・先行調査・通し稽古の前後でリポジトリの変更を比べて捨てる）は詳細のメモ。仮決め（12/4 未明。オーナーの確認待ち）が 5 つあり、詳細のメモに書いた。
- fix-in-parallel: 2026-12-03（13 回目。オーナー）。「修正ループを並列で回せるようにしたい。いまは 1 本ずつ順番なので、1 本 40 分でも進みが遅い」。作るのは watch-while-editing のあとなので、1 行と要件の案までにした。詳細（要件とチェック）は着手が近くなってから `scenarios/fix-in-parallel.md` に書く（詳細のファイルはステップとチェックが要り、空のステップのままだと「通った」と導かれてしまうので、要件の案はここに置く）。
  - 要件の案（オーナーの言葉から。詳細を書くときに r1〜 として移す）:
    - 依存（after）で互いにつながっておらず、直す場所が重ならないシナリオの修正ループを、別々の作業場所（worktree など）で同時に回せる。それ以外のシナリオは、先のものが終わるまで待つ
    - 見張り（修正ループの中の見張り直しを含む）は、それぞれの作業場所で走り、ほかの作業場所の見張りを待たない（watch-while-editing が土台）
    - merge は 1 本ずつ。あとから入るほうは、先に入った分を取り込んでから台本全体の見張り直しをやり直し、その結果で merge してよいかを言い切る。「merge してよい」の判定の意味は変えない
    - 同時に回す数は設定で変えられ、既定は 2 本（使用量のため）
    - 作業場所が分かれても、人の記録（`daihon check`・ページのボタン・承認）や状態が消えたり、ぶつかったりしない
  - 詳細を書くときに効いてくる、いまの作り（とりまとめ役）: 修正ループは、とりまとめ役が 1 本ずつ起動している。開発役は作業中のフォルダ（サブモジュールの作業ブランチ）を直接直し、commit しない。見張りは作業中のフォルダの台本の `state/` に結果を書き、見張りのあいだ見張りのロックを持つ（同じフォルダで 2 本は走れない）。Gekidan の再実行用スクリプトは、`~/Gekidan/.tools/bin` の実行ファイルと `$HOME/Gekidan` という置き場所を使う（quick-start の段で外す予定）。道具の実行ファイルは、作業中のコードをビルドしたもの 1 組だけ。
  - 「直す場所が重ならない」をどう決めるか（シナリオごとに直すリポジトリを書いておく、開発役の差分を見てあとで確かめる、など）と、人の記録と状態をどの作業場所に書くか（元の作業場所に 1 つにまとめる、など）は決めていない。詳細を書く前にオーナーに聞く。
    - 2026-12-03（15 回目。オーナー）: とりまとめ役のお勧めは「シナリオごとに直すリポジトリを台本に書いておき、あとで開発役の差分でも確かめる」と「人の記録と状態は、元の作業場所に 1 つにまとめる」で、オーナーはお勧めどおりと答えた。ただし fix-in-parallel を作る直前に、オーナーがもう一度確かめる。それまでは要件にしない（直すリポジトリを台本のどこに書くかも、そのとき決める）。
  - P1 は、修正ループの待ちが毎日の進みを止めるため（Sakka の案）。リスクフラグの条件にはどれも当たらない（1 台の機械の中で回す。変更を 1 本ずつ取り込んで確かめ直す形には merge queue などの前例がある。git の worktree に頼るのは、watch-while-editing と同じく `third-party-app` に数えない。同時に回す数は設定で、速さの目標ではないので `numeric-target` も立てない）。
  - daemon-auto-fix（デーモンが順番待ちから自動で回す）とは別の行のままにした。fix-in-parallel は、とりまとめ役が起動しても、デーモンが起動しても使える土台。
  - 2026-12-04（昼。オーナー）: 作る直前の確認 2 つと「作る前に要ること」の答え。詳細（ステップとチェック）はまだ書かない（線の中に残すかを、オーナーが見積もりを見て決める。とりまとめ役のお勧めは線の外）。上の要件の案に次を足す（詳細を書くときに r として移す）。上の 15 回目の「シナリオごとに直すリポジトリを台本に書いておく」は、この答えで置き換わった（台本には書かない）。
    - 直す見込みの場所は、台本ではなく Kantoku の側（修正ループの順番待ちの項目）に、ループを起動する側（いまはとりまとめ役、のちにデーモン）が書く。台本の形式には行を足さない（台本は「何ができるようになるか」を書くもので、Sakka はコードの場所を知らない。形式に新しい行を足すと、古い実行ファイルで落ちる）
    - 直す見込みの場所の粒度は、リポジトリより細かく（フォルダやクレート）する。直しの多くが Kantoku に集まるので、リポジトリ単位だと並べられる組がほとんど無いため。見込みが重ならない組だけを同時に回す
    - 見込みは無駄なループを減らすための目安で、本当の守りは「あとから入るほうは、先に入った分を取り込んでから台本全体を見張り直す」。取り込みで衝突したら、開発役に解かせず、そのループを止めて順番待ちに戻し、1 本ずつで回し直す
    - ループが終わったら、開発役の実際の差分と見込みを比べ、外れていたら報告に書く
    - 人の記録と状態は、元の作業場所に 1 つにまとめる。ページと `daihon check` の記録は、いつも元の作業場所に書く。作業場所の見張りの結果を元に持ち帰るときは、ファイルごと上書きせず、チェックごとに取り込み、人の記録は上書きしない
    - 同じ再実行用スクリプトが 2 つの作業場所で同時に走っても、ぶつからない（置き場所・作業用フォルダ・ポート）。オーナーの数（main の 59a53cd の台本）: 再実行用スクリプト 204 本のうち、70 本が `~/Gekidan` か `$HOME/Gekidan` を直接指し、32 本が `~/Gekidan/.tmp/` の決まった名前の作業用フォルダを使い、20 本が決まったポート（17 本は 18787）を使う。このままだと、2 つの作業場所で見張りが重なったときに、どちらも元の `~/Gekidan` の実行ファイルを確かめ、作業用フォルダを消し合い、ポートを取り合う。前提を外す作業は own-script-anywhere（after で縛った）
  - 作る前に要ること（オーナー）: own-script-anywhere を先に作る。チェックの文を変えると検証待ちに戻るので、作り始める前に、何個が戻り、確かめ直しにどのくらいかかるかの見積もりを出す（とりまとめ役が 12/4 昼に出した。数は own-script-anywhere のメモ）。最初の 2 本同時（stale-on-testbed と linux-ci-pass）が、上の決まりで本当に重ならないかも先に確かめる。
    - 12/4 昼にとりまとめ役が確かめた事実: フォルダやクレートの粒度で見ると、stale-on-testbed と linux-ci-pass は重なる（どちらも `daihon-core` の状態・`daihon status`・ページを直す）。linux-ci-pass の r6（CI の run を根拠にした記録の口）を切り出せば、残りは重ならない。
  - 2026-12-04（夕。オーナー）: 「fix-in-parallel は線の外に出します。公開のあとに作るときは、案のとおり B を土台にして、A は portable-scripts と一緒にやる形で OK です。最初の 2 本同時の組は、linux-ci-pass から r6 を切り出してから組んでください。」公開のあとに作るときの順と形:
    - B（土台。own-script-anywhere の作り方）: Gekidan 自身の台本のチェックの文のうち、製品のファイルや実行ファイル・`--root` を `~/Gekidan` で指している 14 個だけを書き換え、残り（見本を写すもの、作業用フォルダだけのもの）は、Kantoku が作業場所ごとに置き場を差し替える。検証待ちに戻るのは 14 個（とりまとめ役が確かめた数）。
    - A: `~/Gekidan` を含む文を全部（通っている 124 個）書き換えるのは、portable-scripts と一緒にやる（portable-scripts はどのみちチェックの文を書き換える回のため）。
    - 最初の 2 本同時の組（stale-on-testbed と linux-ci-pass）を組む前に、linux-ci-pass の r6（CI の run を根拠にした記録の口）を別の行に切り出す。r6 は stale-on-testbed と同じ `daihon-core` の状態・`daihon status`・ページを直すため。切り出すのは組を組むときにする（とりまとめ役の代理回答。公開の前の台本の変更を小さくするため。linux-ci-pass は 11 個とも記録が無いので、切り出しても検証待ちに戻るものは無い）。
    - 要件の案と、作る前に要ること（上）は変えていない。詳細は、作る直前に書く。
  - 2026-12-12: デーモンが並べて回す形は、新しい行 daemon-parallel で受けた（12/11 のオーナーの言葉。メモの「直しを並べて回す」）。この行は、とりまとめ役が起こす修正ループと Gekidan 自身の台本の並列として、そのまま残す。
- fix-stop-on-script: 2026-12-03（15 回目。オーナー）。「開発役が『製品ではなく台本の側の食い違い』と報告したときは、残りの試行を回さずに、その時点で修正ループを止めて、詰まりとして Sakka に渡す。開発役の報告に『原因は製品か、台本か、分からないか』の欄を持たせて、『台本』なら即座に止める。Sakka が仕分けて、台本の側ではないと判断したときは、修正ループに戻す」。12/3 の recheck-before-merge の s6-c1 と script-lint の s7-c1 で、開発役は 2 回目の試行で食い違いと報告したのに、3 回目まで回った。
  - rerun-before-done に足さず別の行にしたのは、rerun-before-done の 1 行が「終わったと言う前に再実行を自分で走らせる」ことで、止まり方と Sakka から戻る道はそこに入らないため。rerun-before-done の r6（食い違ったら自分で直さずに詰まりとして報告する）は変えず、この行はその報告に原因の欄を足して、止まり方を決める（Sakka の判断）。
  - after: recheck-before-merge は、Sakka が仕分けたあとに戻す先を、recheck-before-merge の修正ループの順番待ちにしたため（作る順の縛りではない。recheck-before-merge は通っている）。
  - P1 は、試行を無駄に使うと修正ループ 1 本ぶんの時間（12/3 は 1 本 40〜60 分）がそのまま待ちになるため（Sakka の案）。リスクフラグの条件にはどれも当たらない（1 台の機械の中で、開発役の報告の 1 行を見て止めるだけ。開発役のモデルに頼ることは `third-party-app` に数えない。失敗を見つけたら残りを走らせずに止める形は、CI の fail-fast などに前例がある）。
  - 詳細は `scenarios/fix-stop-on-script.md`。
- view-choices-undo: 2026-12-03（12 回目。オーナー）。browser-view の作り直しが長引いたときに次の回に分けてよい「取り消す」と「判断の選択肢のボタン」を、browser-view から別の行に分けた（Sakka の判断。browser-view の自動のチェックが全部通らないと、オーナーが確かめる見た目の確認が出ないため）。作るのは browser-view の作り直しのすぐあと。くわしくは browser-view と view-choices-undo の詳細のメモ。
- view-jump-to-todo・view-change-summary: 2026-12-04（朝。オーナー）の、公開の線に入れなくてよい小さな直し 2 つ。browser-view と view-choices-undo は全部のチェックが人の記録まで通っているので、そこに足さず、定義も変えずに、別のシナリオにした。直し 2 は形式（詳細の見出し `## 変更の要約`）・Sakka のスキル・ページにまたがるので、直し 1 を先に通せるように 2 本に分けた（Sakka の判断。とりまとめ役の代理回答のとおり）。リスクフラグの条件にはどれも当たらない（1 台の機械の中のページの直しで、ページの中のリンクと変更の記録には前例がある）。P2 は browser-view と同じ（Sakka の案）。くわしくは各詳細のメモ。
- copy-build-no-stale: 2026-12-05（未明）。GitHub の Issue #37。オーナー「次に作るのは #37、その次が #1 でお願いします。どちらも『merge してよい』の信頼に関わるためです」。yaml-crate-swap の修正ループで、見張りの写しの中の `cargo test` が共有のビルドの置き場に「消えた写しの場所を覚えた生成物」を残し、製品は壊れていないのに判定が「merge しない」になった。watch-while-editing は全部のチェックが通っているので、そこに足さず、定義も変えずに別の行にした（view-jump-to-todo と同じ扱い）。P1 はオーナーの言葉のため（とりまとめ役の代理回答）。リスクフラグの条件にはどれも当たらない（1 台の機械の中で、Cargo という手元のビルドの道具の振る舞い。git と同じく `third-party-app` に数えない。直し方が効くかは新しいチェックが落ちる・通るで分かるので、先行調査は作らない）。くわしくは詳細のメモ。
  - copy-link-build-only との食い違い（Sakka の判断。とりまとめ役のお勧めどおり）: copy-link-build-only を after でこの行に縛り、copy-link-build-only の行の説明・r1・r3・r4・s1-c1・s2-c1 のうち「`target` がシンボリックリンクである」ことを見ていた所を、「ビルドの置き場が写しにあり、すでにビルドしたものが使える」という振る舞いの形に直した（リンクにするか、写しごとの置き場にするかを縛らないため）。copy-link-build-only は 2 個とも記録が無いので、確かめ直しの手間は増えない。
- 別のプロジェクトで使い始める（summary-no-commit・write-close-and-allow・skill-ask-example・rust-version-true）: 2026-12-06（未明）。GitHub の Issue #33、#30 と #29、#34、#36（とりまとめ役の依頼）。オーナーの言葉（12/5 22 時）「ここからは、案内と、別の実物のプロジェクトで使うことに移ります。」（12/5 23 時）「別のプロジェクトで使い始めると効くもの 5. #33 … 6. #30 … と #29 … 7. #34 … 8. #36 …」。
  - 行は 4 本（とりまとめ役のお勧めどおり）。#30 と #29 はオーナーが 1 つの番号にまとめ、どちらも Sakka の中で閉じるので 1 行にした。#34 は write-script に足さず別の行にした（write-script はまだ通っておらず、足すとこの直しがそれを待つため）。並びはオーナーが決めた作る順で、4 本とも P1 にした（同じ優先度なら一覧の上から着手されるので、順が守られる）。
  - 4 本のあいだに after を付けていない（修正ループを 1 本ずつ回すとき、前の行が通っていないと後ろが見張られない形にしない。オーナーの指示）。まだ通っていない write-script にも縛っていない。rust-version-true の after は先行調査 headless-linux（可）だけ。
  - ほかのシナリオのチェックの文は変えていない（検証待ちに戻るものは無い）。write-script のメモに 1 行書き添えただけ（メモは定義のハッシュに入らない）。
  - 今回は作らない（オーナーの指示）: #51、#22、#18、#9、#3。#21（`daihon-core` を tag で指す）も台本に書かない（とりまとめ役が案だけ出す）。
  - 開発役への注意（4 本に共通）: Kantoku と Sakka は `daihon-core` を GitHub の Daihon の `dev` の決まった commit から取る（`Cargo.lock` に固定）。1 回の修正ループの中で、`daihon-core` に足したものを Sakka から使うことはできない。Daihon の直しと Sakka の直しは、それぞれのリポジトリの中で閉じる形にする。
  - くわしくは各詳細のメモ。
- v0.1.1 の前に（sakka-agent-mark・daihon-version-up・version-set-pin）: 2026-12-06（朝）。GitHub の Issue #60 と、版の番号上げと #21 の b（とりまとめ役の依頼）。オーナーの言葉（12/6 朝）「#60 を直す。…「人の確認はエージェントには記録できない」は約束の芯なので、v0.1.1 に入れたいです。」「版の番号上げの修正ループを 1 本。Daihon を 0.1.1 にしてから、Kantoku と Sakka を 0.1.1 にし、daihon-core をその Daihon の commit に固定する（#21 の b と、3 つの組み合わせをそろえることを、この回で一緒に）。」
  - 版の番号上げは 2 本に分けた（Daihon の commit が GitHub に push 済みでないと Kantoku と Sakka が指せず、開発役は push しないため。くわしくは daihon-version-up のメモ）。作る順は一覧の並び（3 本とも P1）。3 本のあいだに after を付けていない（オーナーの指示）。
  - ほかのシナリオのチェックで変えたのは、write-close-and-allow の s1-c1・s1-c2・s2-c2 の 3 つだけ（Sakka のエージェントに目印が付くと、代役のエージェントが打つ人の記録が断られて落ちるため。人の記録を目印の無い別のシェルで作る形に直した。くわしくは write-close-and-allow のメモ）。この 3 つは検証待ちに戻る。
- 次の版（Gekidan に頼むだけで進む）: 2026-12-06（昼。オーナーの言葉は 12/6 昼の依頼。とりまとめ役の依頼で、案と質問まで）。オーナー「私や、あとで作る秘書のエージェントが、Sakka・Kantoku・Daihon を個別に意識せず、『Gekidan に頼む』だけで開発が進むようにしたい」。今回の行はどれも案で、オーナーが答えるまで作り始めない。詳細のファイルは書いていない（答えで形が変わるため。空のステップのファイルは「通った」と導かれるので作らない。fix-in-parallel と同じく要件の案をここに置く）。下の「Q<n>」は、とりまとめ役に渡した「聞きたかったこと」の番号。
  - 2026-12-06（13 時すぎ）: オーナーが 39 個に答えた（下の「オーナーの答え」）。行の案と作る順は「その形で進めてください」（オーナー）。グループの見出しから「案。オーナーの答えを待つ」を外した。作る順は、dev-everywhere（新しい行）→ fix-files-across-commits → script-keep-mark → fix-verdict-unverified の順に 1 本ずつ修正ループを回し、この 4 本は互いに after で縛らない（オーナー）。4 本は詳細（要件・手順・チェック）まで書いた（とりまとめ役の依頼）。sakka-in-agent から後ろの詳細は、着手が近くなってから書く（オーナー）。下の「詳細のファイルは書いていない」「空のステップのファイルは作らない」は、sakka-in-agent から後ろの行のこと。
  - オーナーの答え（12/6 13 時すぎ。下に書くもののほかは全部お勧めどおり）:
    - お勧めどおりのもの（問いの要点）: Q1 検証待ちが残ったら判定を「merge しない」にする／Q3 置いてあるスクリプトも次の再実行の前に作り直しに回す／Q4 ループの前からあった変更は別の欄に出す／Q5 デーモンの本体を 2 本に分ける／Q6 上限は 1 日あたりの修正ループの本数と 1 本あたりの時間で数える／Q7 上限は機械ごとのデーモンの設定に書き、1 日の区切りは手元の 0 時／Q8 上限に来ても動いている 1 本は最後まで回す／Q10 入れられずに終わった回を数え、オーナーか Sakka が手を入れたら 0 に戻す／Q13 デーモンは push せず CI も待たない／Q14 Gekidan のサブモジュールの指す先は動かさない／Q17 判断の選択肢は「入れる／入れずに順番待ちに戻す／このシナリオを止める」の 3 つ／Q18 daemon-auto-merge の前に fix-stop-owner-return を作る／Q19 「作る」理由の項目も今の `state/fix-queue.json` に並べる／Q20 順番待ちに入れられるのは詳細があり依存を満たしペルソナが承認済みのものだけ／Q21 sakka-in-agent を新しい意味にし前の意味は skill-in-agent へ／Q22 1 回で書く起動は `SAKKA_AGENT_ONESHOT_CMD`／Q23 入力は依頼のファイル、出力は標準出力の JSON／Q24 質問は id・問い・お勧め・理由・選択肢を持つ／Q26 質問が残っても書けた分は commit する／Q27 答えたら問答の記録から新しく 1 回回す／Q28 入口は Gekidan のリポジトリの `gekidan` のクレート／Q29 プロジェクトは入口に登録し、新しく作ったものは自動で登録／Q30 様子を見るの初版はコマンドと `--json` だけ／Q31 判断は詰まりの発見とデーモンの判断待ちから出す／Q32 入口に承認と人の確認の記録の口を持たせない／Q34 頼むと 1 行のあとに詳細まで書く／Q35 新しいプロジェクトは置き場を指定し、GitHub のリポジトリは作らない／Q36 新しい行は P1 で並びが作る順／Q37 デーモンは既定では回さない／Q38 作る順は案のとおり／Q39 秘書はペルソナに足さず `@solo-dev` のまま。
    - Q2: はい（外す書き方だけ）。ただし、空の値にする書き方（`DAIHON_AGENT=` など）と、環境ごと消す書き方（`env -i` など）も「外す」に含める。
    - Q9: はい（そのシナリオだけを止めて次に進む）。エージェントの使用量の上限に当たって失敗したときも、環境の問題として扱い、落ちた回に数えずに、デーモン全体を止めて知らせる。
    - Q11: はい（入れなかった直しはシナリオごとのブランチに残し、作業中のフォルダは次の回の前に元に戻す）。とりまとめ役が添えた条件も入れる: 始める時点で作業中のフォルダに commit していない変更があれば、デーモンは回さずに知らせる（人の作業中の変更を「元に戻す」で消さないため）。
    - Q12: いいえ。Sakka と Gekidan にも `dev` を作り、4 つのリポジトリを同じ決まりにする（`dev` で作業し、デーモンが自動で入れるのも `dev` まで。`main` は公開した状態で、入れるのはオーナーの OK）。理由（オーナー）は、これから作る行の多くが Sakka と Gekidan に入り、前の直しが次の土台にならないとすぐ困ることと、Gekidan の `main` が初めての人が clone する入口であること。作る順の最初に切り替えを入れ、`.gitmodules`・CI の対象のブランチ・`CLAUDE.md` と `AGENTS.md` の決まりも合わせて直す → 新しい行 dev-everywhere。
    - Q15: はい（道具が違うと出たら 1 回だけ作り直して出し直す）。作り直しのコマンドを書く設定ファイルは、開発役が変えたらその回を入れない対象（守るファイル）に入れる。
    - Q16: はい（デーモンが回しているあいだ、Sakka を直接打ったら断って終わる見込みを出す）。ただし、入口の「頼む」は断らずに預かり、空いたときに Sakka が書く。頼んだ側には、預かったことと、書き始める見込みを返す。
    - Q25: はい（問答の記録は git に入れない実行時ディレクトリ）。あわせて、台本のメモに依頼や答えを写すときは、個人の情報（名前、連絡先、メールの中身など）を入れない、を Sakka のスキルに足す（入口経由だと、依頼の文に個人の話が混ざりやすくなるため）。
    - Q33: はい（質問が残らず、ペルソナの変更も無ければ、すぐ順番待ちに入れる）。設定で「読んでから入れる」に切り替えられるようにし、既定は「すぐ入れる」。そのかわり、頼んだときの返事と「様子を見る」に、足した行と変えた行を 1 行ずつ必ず出す（あとから読んで止められるようにするため）。
    - 足すもの（質問に無かったこと）: 入口の「頼む」は、修正ループの中から呼ばれたとき（開発役の目印や、Sakka が起動したエージェントの目印が付いているとき）は受け付けない。作っている途中のエージェントが、自分で次の仕事を増やせないようにするため。
    - とりまとめ役が質問を渡すときに添えた帰結（オーナーはそれを読んだ上で答えた）: Q13 は push しないので CI はだれかが push するまで走らない。Q15 は作り直しのコマンドをプロジェクトの設定に書くことになる。Q28 は Gekidan のリポジトリに初めてコードが入り、Quick start と CI のビルドが 1 つ増える。Q3 は Gekidan の台本に目印を外している再実行用スクリプトがいま 0 本。
    - オーナーの今回の言葉: 台本のメモに個人の情報（名前、連絡先、メールの中身など）を写さない。
  - dev-everywhere: Q12 の答えで足した行（くわしくは詳細のメモ）。daemon-auto-merge を after でこの行に縛り、1 行の「作業用のブランチ」を「dev」にした（デーモンが自動で入れるのは dev まで）。
  - 行の分け方（Sakka の案）: 3 は「前に済ませる 3 本」（#53 → fix-files-across-commits、#62 → script-keep-mark、#51 → fix-verdict-unverified）と、本体 2 本（daemon-auto-fix: 回す・上限・止まり方、daemon-auto-merge: 入れる・判断）、デーモンが拾う順番待ちに入れる口 1 本（fix-queue-request）。上限と止まり方を回す行に入れたのは、上限と止まり方のないデーモンは夜に任せられず、別々に出せないため（Q5）。4 は 2 本（sakka-in-agent: 決まった形で 1 回書く、sakka-answer: 答えを渡して続ける）。5 は 4 本（gekidan-status・gekidan-ask・gekidan-answer・gekidan-new-project）。人もエージェントも使えること（コマンドと --json、目印）は 5 の各行の要件に入れ、行を分けなかった。
  - 前に済ませる 3 本を別の行にしたのは、足す先の script-lint・fix-review-hints・fix-git-moves・recheck-before-merge が全部通っていて、足すと「通った」でなくなるため（view-jump-to-todo と同じ扱い）。daemon-auto-fix を 3 本に after で縛ったのは、オーナー「作る前に、次の 3 つを済ませる」のため。#51 の答えが「今のまま」なら、fix-verdict-unverified は見送りに移し、daemon-auto-fix の after から外す（そのときデーモンは判定とは別に「検証待ちが残っている」を見て入れない）。→ Q1 の答えが「はい」だったので、fix-verdict-unverified は残した。
  - sakka-in-agent の 1 行を書き換えた: 前の意味（いつものコーディングエージェントにスキルを入れ、その中で対話する）は新しい id の行 skill-in-agent（P2）に移し、先行調査 agent-skill-load と `third-party-app` もそちらに移した。sakka-in-agent の id は、オーナーが今回この意味で名指ししたので残した（詳細も状態も無く、消した id の使い回しには当たらないと見た。Sakka の判断。Q21）。新しい sakka-in-agent はリスクフラグの条件に当たらない（呼ぶ側はコマンドを打つだけで、Sakka が起動するエージェントは今の `sakka write`・`sakka add` と同じ差し替えの口を使う。続けるときもエージェントの CLI の会話を続ける機能に頼らず、問答の記録から新しく 1 回回す案のため。頼るなら `third-party-app` と先行調査が要る。Q27）。after から write-script（作りかけ）を外した（通っていない行に縛ると待ちになるため。前の回と同じ扱い）。
  - daemon-auto-fix は P2 から P1 に上げた（オーナーの名指し）。新しい行もすべて P1（同じ優先度なら一覧の上から着手されるので、並びが作る順になる。Q36）。グループを修正ループから「次の版」に移した。
  - リスクフラグ（Sakka が条件に 1 つずつ当てた）: daemon-auto-merge の `multi-machine` は、判断のカードを Air のブラウザから押すため（fix-stop-owner-return・view-choices-undo と同じ。先行調査は browser-view-access（可）を共有）。ほかは当たらない。自動で作業用のブランチに入れるのは git の操作で、`third-party-app` に数えない（ほかの修正ループの行と同じ）。通ったものを自動で入れる形には merge queue やマージの bot の前例があり `no-prior-art` でもない。使う量の上限はプロダクトが守る設定で、速さや容量の目標ではないので `numeric-target` は立てない（12/3 の仮決めのまま）。新しいプロジェクトは手元にフォルダを作るだけで、GitHub のリポジトリを作らない案（Q35）なので当たらない。作らせる案になったら `third-party-app` を立てて先行調査を考える。新しい先行調査は作っていない。
  - after の案: 一覧の並びが作る順で、after は「上に足す土台」と、オーナーが言った「作る前に済ませる」だけに張った。gekidan-status を stuck-notify と manual-batch に縛ったのは、オーナー「この 2 つは、あとで入口の『様子を見る』に出す中身」のため（A は今まさにとりまとめ役が進めている）。daemon-auto-merge を fix-stop-owner-return（P2、詳細あり・未検証）に縛ったのは、判断のカードの「入れずに順番待ちに戻す」が、その行の「判断待ちをページから順番待ちに戻す口」と同じになるため（Sakka の案。Q18）。
  - A とのつながり（stuck-notify・manual-batch のチェックの文は変えていない）: gekidan-status の「判断」は、stuck-notify が置く詰まりの発見（`from: watcher`・`kind: stuck`、未仕分けのもの）とデーモンの判断待ちから、「人の確認」は manual-batch の `kantoku manual --json` から出す案（Q31）。stuck-notify の知らせのファイル（`.kantoku/notifications.jsonl`）は足していくだけの試験用の出力先なので、様子を見るの数には使わず、鳴らす口としてだけ使う。stuck-notify の発見の本文の最後の `sakka consult --finding …` は、様子を見るの「次にすること」にそのまま出す。デーモンが止まったときの知らせ（daemon-auto-fix）も、stuck-notify の知らせと同じ形と出力先にする案。
    - 気づいたこと（Sakka の読み。確かめていない）: manual-batch の s2-c1 は、手順の中で `daihon check … --pass` を打つ。目印のある所（修正ループの開発役の再実行など）で走ると、v0.1.1 からは断られて落ちるはず。目印の無い見張りでは今までどおり通る見込み。チェックの文は変えていない。script-keep-mark の「目印のある所では 77 で理由を出す」は、こういうチェックを受ける案でもある。
  - 要件の案（詳細を書くときに r として移す。12/6 13 時すぎのオーナーの答えに合わせて直した。括弧の Q は、その答えから来た所）:
    - fix-files-across-commits（#53）・script-keep-mark（#62）・fix-verdict-unverified（#51）: 詳細（`scenarios/<id>.md`）に移した。案からの変えどころは各詳細のメモ（script-keep-mark は Q2・Q3、fix-files-across-commits は Q4、fix-verdict-unverified は Q1 の範囲の決め方）。
    - fix-queue-request:
      - 修正ループの順番待ちに、シナリオを「作る」の理由と日時つきで入れる口と、外す口がある（入れるのは Kantoku だけ。台本の中身は変わらない）
      - 詳細が無い、依存を満たさない、使うペルソナが未承認のシナリオは入らず、理由が出る（Q20）
      - 置き場は今の `state/fix-queue.json` で、「作る」と「前から落ちていた」を同じ並びに置き、どちらで入ったかが項目で分かる（Q19）。形式（scenario-format の 18.7）に入った理由の項目が増えるので、Daihon の `daihon-core` の直しと、Kantoku・Sakka の `daihon-core` の付け替え（`rev`）が要る（作る側への注意）
      - 順番待ちを見ると（`kantoku fix --queue`、`daihon view`）、どちらの理由で入ったかが分かる。`--json` に同じ中身が出る
    - daemon-auto-fix:
      - デーモンは、設定で有効にしたときだけ、順番待ちのいちばん古いシナリオから 1 本ずつ修正ループを回す（並列にしない。既定は回さない。Q37）
      - 使う量の上限は「1 日あたりの修正ループの本数」と「1 本あたりの時間」で数え（Q6）、機械ごとのデーモンの設定（プロジェクトをまたいで 1 つ）に書き、1 日の区切りは手元の時刻の 0 時（Q7）。上限に来たら次を始めずに止まり、止まったことと理由が知らせ（試験用の出力先）と様子を見るに出る。動いている 1 本は最後まで回す（Q8）
      - 判定が「merge しない」、詰まり、台本の側の食い違い（fix-stop-on-script）で終わったら、そのシナリオだけを止めて知らせ、次の順番待ちに進む（Q9）
      - 道具が違う・環境の問題のように、どのシナリオでも同じになるものは、落ちた回に数えずに、デーモン全体を止めて知らせる。エージェントの使用量の上限に当たって失敗したときも、環境の問題として扱う（Q9。オーナー）
      - 同じシナリオが入れられずに 3 回終わったら、そのシナリオは止まり、オーナーの判断待ちになる。数えるのはデーモンが回して入れられずに終わった回で、オーナーか Sakka が手を入れたら 0 に戻る（Q10）
      - 回し始める時点で、作業中のフォルダに commit していない変更があれば、回さずに知らせる（Q11。人の作業中の変更を「元に戻す」で消さないため）
      - 入れなかった直しはシナリオごとのブランチに commit して残り、作業中のフォルダは次の回の前に元に戻る（Q11）
      - 締めで道具が「いまのソースと違う」と出たら、1 回だけ作り直して判定を出し直し、それでも違えば判断に回す（Q15。#61 もここで受ける）。作り直しのコマンドはプロジェクトの設定に書き、その設定ファイルは守るファイル（開発役が変えたら、その回は入れない）にする（Q15。オーナー）
      - 回しているあいだは、デーモンの見張りの予定とぶつからない。Sakka を直接打つと書き始めずに断り、終わる見込みを出す。入口の「頼む」は断らずに預かる（Q16。gekidan-ask）
      - 開発役は今までどおり目印つきで動き、人の記録はできない。外部には送らない
      - デーモンの状態（回している修正ループ、止まった理由、今日の使った量と上限、預かっている頼み）が `kantoku daemon status` と `--json` に出る
    - daemon-auto-merge:
      - 判定が「merge してよい」で、締めの一覧（今回足したチェックが着手前から通っていた／開発役が前からある文書やテストを変えた／git の動き／道具がいまのソースと違う・比べられない）にどれも出ず、守るファイル（作り直しのコマンドの設定、Q15）も変わっていない直しだけを、デーモンが `dev` に入れる
      - 入れる先は、4 つのリポジトリとも `dev`（dev-everywhere）。`dev` が無いリポジトリでは、シナリオごとのブランチまでで止まる。`main` には入れない（`main` に入れるのはオーナーの OK。Q12）
      - 1 つでも出たら入れずに、ページの「あなたがやること」に判断として出し、締めの一覧のどれが出たかと、直しの残っているブランチが読める
      - 判断の選択肢は「入れる／入れずに順番待ちに戻す／このシナリオを止める」の 3 つで、押すとその記録が人の記録として残り、デーモンが次の回で反映する（Q17）。目印のある所からは押せない。「順番待ちに戻す」は fix-stop-owner-return と同じ口（Q18）
      - push はしない（Q13。CI はだれかが push するまで走らない）。Gekidan のサブモジュールの指す先は動かさない（Q14）
      - 入れたこと・入れなかったことと理由が、様子を見ると知らせに出る
    - sakka-in-agent:
      - 依頼のファイル（今の依頼文の見出しの形。Q23）を渡すと、Sakka が対話なしで 1 回だけ台本を書いて終わる
      - 起動は `sakka add` と同じ 1 回きりの差し替えの口（`SAKKA_AGENT_ONESHOT_CMD`）を使い、`SAKKA_AGENT_CMD` の決まりは変えない（Q22。前からのオーナーの言葉）
      - 出力は標準出力の決まった形の JSON（書けたか、今回の差分の行、形式チェックの件数、聞きたかったこと、commit）。形式チェックのエラーが残ったら、書けなかったと分かる終了コードで終わる（Q23）
      - 聞きたかったことは 1 つずつ id・問い・お勧め・理由・選択肢を持ち、「はい／いいえ／別の形」で答えられる（Q24）
      - 呼ぶ側の目印の有無によらず、Sakka が起動するエージェントには目印が付き、承認と人の確認は記録できない。承認が要るペルソナがあれば、人が自分の端末で打つコマンドが出力に入る
      - 書けた分は、質問が残っていても、形式チェックが通れば今までどおり commit される（Q26）
      - デーモンが修正ループを回しているリポジトリでは、書き始めずに断り、終わる見込みを出す（Q16）
      - Sakka のスキルに、台本のメモに依頼や答えを写すときは個人の情報（名前、連絡先、メールの中身など）を入れない、という決まりが入る（Q25。オーナー。この行に入れたのは、依頼の文を受けて書く入口がこの行のため。Sakka の判断）
      - 依頼のファイルの形と出力の形が、Sakka の README に書かれている
    - sakka-answer:
      - 前の回の質問の id ごとに答え（はい／いいえ／別の形と文）を渡すと、エージェントの会話を続ける機能に頼らず、前の問答の記録と台本を材料に、新しく 1 回回して続きが書かれる（Q27）
      - 答えた質問は残らず、新しい質問と答えていない質問だけが返る。残っている質問の一覧を `--json` で読める
      - 答えには誰の答えか（オーナー／代理）を持たせ、台本のメモにも区別して残る（今の「オーナー」「とりまとめ役の代理回答」の書き分けを決まった形にする）。メモに写すときは個人の情報を入れない（Q25）
      - 問答の記録は、リポジトリの実行時ディレクトリに置き、git に入れない（Q25）
    - gekidan-status:
      - 1 つのコマンドで、登録したプロジェクトごとに、進んでいること（修正ループ・見張り・デーモン・順番待ち・預かっている頼み）と、自分待ち（承認・人の確認・判断・質問）が 1 画面に並ぶ。`--json` に同じ中身が出る。初版はコマンドと `--json` だけで、ページは各プロジェクトの `daihon view` の場所を出すまで（Q30）
      - 頼んで足した行と変えた行が、1 行ずつ出る（Q33。オーナー。読んでから止められるように）
      - 自分待ちの項目ごとに、次にすること（人が自分の端末で打つコマンド、ページの場所、答えるコマンド）が出る
      - 中身の出どころは A とのつながり（上）のとおり（Q31）
      - プロジェクトを登録する口と外す口がある（Q29）。台本が読めないプロジェクトがあっても、ほかのプロジェクトは出る
      - 入口は Gekidan のリポジトリの `gekidan` のクレートで、3 つの道具のコマンド（`--json`）を呼ぶだけで、台本の形式を自分で読まない。3 つの道具のコマンドはそのまま使える（Q28。Gekidan に初めてコードが入り、Quick start と CI のビルドが 1 つ増える）
      - 入口には承認と人の確認を記録する口が無い（Q32）
    - gekidan-ask:
      - プロジェクトとやりたいことの文を渡すと、sakka-in-agent の形で Sakka が 1 回書き、1 行と詳細（要件とチェック）まで書く（Q34）
      - 質問が残れば質問が返り、順番待ちには入らない。質問が残らず、ペルソナの変更も承認待ちも無ければ、すぐ順番待ちに入る。設定で「読んでから入れる」に切り替えられ、既定は「すぐ入れる」（Q33。オーナー）
      - 頼んだときの返事に、足した行と変えた行が 1 行ずつ必ず出る（Q33。オーナー）
      - デーモンが修正ループを回している、または Sakka が書いているあいだは、断らずに頼みを預かり、空いたときに Sakka が書く。返事には、預かったことと、書き始める見込みが出る（Q16。オーナー）
      - 目印 `DAIHON_AGENT` が付いている所（修正ループの開発役、Sakka が起動したエージェント）から呼ばれたら、受け付けずに理由が出る。作っている途中のエージェントが、自分で次の仕事を増やせないようにするため（オーナーの足し）。目印の無いエージェント（あとで作る秘書など）は、人と同じに使える
      - デーモンが回していれば作られ、回していなければそう出る
      - 人向けの文と `--json` が返る。承認は人が自分の端末で打つコマンドとして返る
    - gekidan-answer:
      - 質問の id ごとに答えると、sakka-answer の形で続きが書かれ、残った質問が返る
      - 質問が無くなったシナリオは、gekidan-ask と同じ条件で順番待ちに入る（「読んでから入れる」の設定と、足した行・変えた行の 1 行ずつも同じ）。`--json` が返る
    - gekidan-new-project:
      - 置き場とプロジェクトの id を渡すと、`git init`・`.daihon.toml`・Sakka のスキル・入口への登録までが済む。GitHub のリポジトリは作らない（Q35）
      - 続けてやりたいことを渡せば、頼むと同じに台本を書くところから始まる
      - すでにファイルがある所では作らずに止まり、登録だけする口を案内する
      - `--json` が返る
  - 今回は作らないもの（オーナー）: 秘書のエージェントそのもの、修正ループの並列（fix-in-parallel は線の外のまま）、ページの中での質問（view-ask）、出力の英語化、Yakusha、判定モデル。
  - 2026-12-06（15:45 のあと。とりまとめ役の依頼）: sakka-in-agent・sakka-answer・gekidan-status・fix-queue-request の詳細（要件・手順・チェック）を書いた。上の要件の案は各詳細の `## 要件` に移した（案からの変えどころは各詳細のメモ）。作る順は一覧の並びのとおり、1 本ずつ修正ループを回す。4 本とも、代役のエージェント（`sh` の小さなスクリプトや偽の `claude`）で確かめ、本物のモデルは呼ばない。daemon-auto-fix から後ろの詳細は書いていない。
    - fix-queue-request を 2 本に分け、Daihon の分を新しい行 fix-queue-reason（P1）にして、その前に置いた。fix-queue-request を after で fix-queue-reason に縛った（Kantoku が新しい `daihon-core` を指すには、Daihon の分が先に `dev` に入って push されている必要があるため）。とりまとめ役の依頼の (a)（Kantoku の側だけで足す）は取れないと Sakka が確かめた（`daihon-core` の順番待ちの読み手と片づけが、落ちたチェックの無い項目を捨てるため。くわしくは fix-queue-reason のメモ）。
    - sakka-in-agent の要件の案の「デーモンが修正ループを回しているリポジトリでは断る」（Q16）は、この行から外し、daemon-auto-fix で入れることにした（Sakka がデーモンの様子を知る口がまだ無いため）。
    - fix-queue-request の「目印の付いた所からは受け付けない」は、お勧めの形での仮決め（前の回の聞きたかったことの答えがまだ無い）。
    - ほかのシナリオのチェックの文は変えていない（検証待ちに戻るものは無い）。
  - 前の 2 回の「聞きたかったこと」（12/6 の 13 時 40 分の 4 つと、16 時 25 分の 8 つ）には、オーナーの答えがまだ無い。とりまとめ役は、Sakka のお勧めの形で進めている（とりまとめ役の依頼で残した）。そのうち新しい行を足す話（`gekidan` を CI のビルドに入れる行、`gekidan` の `build-info` の行、様子を見るの「判断」に先行調査を足すこと）は、オーナーの答えが来るまで作らない。
  - 2026-12-06（夕。とりまとめ役の依頼）: daemon-auto-fix の詳細（要件・手順・チェック）を書いた。材料はオーナーの 12/6 昼の言葉と 13 時すぎの答え（Q5〜Q11、Q13〜Q16、Q37）。代理の答え（とりまとめ役の読み）から取ったところは、各詳細のメモに「代理の答え」と書いた。
    - 3 本に分けた（Sakka の判断）: daemon-auto-fix（回す・既定は回さない・上限・止まり方・状態の表示・知らせ）→ daemon-fix-rebuild（道具が違うときに 1 回だけ作り直す、Q15。デーモン自身が古いときの起き直し）→ sakka-busy-refuse（デーモンが回しているあいだ Sakka が断る、Q16 の前半）。作る順は一覧の並びのとおり 1 本ずつ。理由: daemon-auto-fix だけでも、道具が違えばデーモン全体を止めて人を待つので安全に出せる。作り直しは道具の写しが要って重い。Sakka の断りは Sakka のリポジトリの直しで、修正ループを 1 本ずつ回すため。上限と止まり方は、回すことと分けずに daemon-auto-fix に入れた（上限と止まり方のないデーモンは夜に任せられないため。Q5 のときの理由のまま）。
    - daemon-auto-fix だけが入った時点の振る舞い（とりまとめ役の代理の答えどおり）: デーモンは直しを入れない。1 本回して作業中のフォルダに変更が残ったら（判定によらず）、次を始めずに「直しが残っている。入れるか戻すかは人」と知らせて待ち、人が commit するか戻すと次から続く。Q11 の後半（入れなかった直しをシナリオごとのブランチに残し、作業中のフォルダを戻す）は daemon-auto-merge に回した（デーモンが git を書き換える話のため）。
    - after を変えた行: daemon-auto-merge に daemon-fix-rebuild を足した（締めの一覧の「道具がいまのソースと違う」の前に、作り直しが入るため）。gekidan-ask に sakka-busy-refuse を足した（Sakka の断りの終了コードを見て頼みを預かるため）。チェックの文は変えていない。
    - sakka-in-agent の要件の案から外した「デーモンが回しているリポジトリでは断る」（Q16）は、sakka-busy-refuse で入れた。
    - エージェントの使用量の上限（Q9）は、開発役の CLI が 0 でない終了コードで終わったらデーモン全体を止める形にし、設定した文に当たったときは理由の名前を「使用量の上限」にする（偽の開発役で確かめる）。本物の CLI が上限のときに 0 でない終了コードで終わるかは確かめられていないので、`third-party-app` は立てず、確かめる行を足すかは聞きたかったことにした。
    - ほかのシナリオのチェックの文は変えていない（検証待ちに戻るものは無い）。gekidan-status のメモの「今回は変えない」の出どころを、とりまとめ役の代理の答えと書き直した（メモだけ）。
  - 2026-12-06（夜。とりまとめ役の依頼）: daemon-auto-merge・gekidan-ask・gekidan-answer・gekidan-new-project の詳細（要件・手順・チェック）を書いた。材料はオーナーの 12/6 昼の言葉と 13 時すぎの答え（Q11〜Q18・Q29・Q33〜Q35 と目印の足し）。代理の答え（とりまとめ役の読み）から取ったところは、各詳細のメモに「代理の答え」と書いた。上の要件の案は各詳細の `## 要件` に移した（案からの変えどころは各詳細のメモ）。
    - **作る順**（Sakka の案）: daemon-auto-merge → gekidan-ask → gekidan-ask-hold → gekidan-answer → gekidan-new-project の順に 1 本ずつ修正ループを回す。daemon-auto-merge だけが Kantoku の直しで、ほかの 4 本は Gekidan のリポジトリの入口 `gekidan` の直し。
    - **Daihon を変える行は足していない**: デーモンの判断待ちは、`kind: stuck` の発見に `choices` を付けて置けば、いまのページ（fix-stop-owner-return で入った発見の選択肢）でボタンつきのカードになり、`daihon-core` の `rev` の付け替えも要らない（とりまとめ役の確かめた事実）。ページのカードの決まり文句（「詰まりの知らせ：」「次の Sakka の回が台本に書きます」「Sakka と相談する」）がデーモンの判断待ちに少し合わないので、直すかは聞きたかったこと。直すなら Daihon の行を先に通す。
    - **gekidan-ask を 2 本に分けた**: 預かる形（Q16 の後半）を新しい行 gekidan-ask-hold（P1）にした。預かったものを空いたときに書くには入口が待つ役を起こす仕組みが要り、確かめ方も別のため。gekidan-ask の after から sakka-busy-refuse を外して gekidan-ask-hold に付け、gekidan-answer の after の gekidan-ask を gekidan-ask-hold に替えた（答えも預かるため）。
    - 空いたときにだれが書くか（とりまとめ役の確かめた事実の候補 (a)〜(c)）は、入口が預けたときに待つ役のプロセスを起こす形にした（Kantoku と Sakka を変えずに済み、だれも `gekidan` を打たなくても書かれる）。くわしくは gekidan-ask-hold のメモ。聞きたかったことにも出した。
    - **目印**: 入口の「頼む」「答える」「作る」は、目印 `DAIHON_AGENT` があれば値によらず断る形を初版にした（Sakka が起動したエージェントの目印は親の値を受け継ぐので、値では見分けられないため）。秘書に目印を付けて使う形にするかは聞きたかったこと。
    - daemon-auto-merge は、作業中のフォルダが `dev` でないリポジトリとサブモジュールのあるリポジトリでは、今までどおり `fix_left` で待つ（Gekidan 自身はサブモジュールがあるので、とりまとめ役の今の手順のまま）。これで、daemon-auto-fix・daemon-fix-rebuild のチェック（写しを既定のブランチで作り、`fix_left` を見る）の文を変えずに済む。
    - ほかのシナリオのチェックの文は変えていない（検証待ちに戻るものは無い）。
- v0.2.0 の前に: 2026-12-07（とりまとめ役の依頼。オーナーが終わりのまとめ（12/7 03:10）の確認に答えた）。オーナーの言葉は各詳細の概要に写した。ここで「代理の答え」と書いたものは、とりまとめ役の読み（本人の言葉ではない）。
  - オーナーの順: #65 の直し → 本物での試し → 版上げ（0.2.0）→ main に早送り → tag。版上げは今回は書いていない（あとで別に頼まれる）。
  - **行の分け方**（Sakka の判断。代理の答えの見立て 3〜4 本を、1 本を小さくする方向で 5 本にした）:
    - fix-verdict-all-auto（Kantoku）: 修正ループの終わりに、対象のシナリオの自動のチェックが 1 つでも通っていなければ、理由によらず「merge しない」。締めに「確かめられなかったチェック」の一覧。
    - daemon-merge-all-auto（Kantoku）: デーモンが dev に入れる条件に「担当のシナリオの自動のチェックが全部通っている」を、判定とは別に状態から数えて足す。
    - inside-run-mark（Kantoku・Sakka・Gekidan）: 中から呼ばれた印 `GEKIDAN_INSIDE_RUN` を足し、開発役と Sakka のエージェントに付ける。入口（頼む・作る。答えるは中からの印でだけ断る形まで）と、順番待ちに入れる口・外す口は、その印があるときだけ断る。人の記録の断りは変えない。
    - script-keep-inside-mark（Kantoku）: 再実行用スクリプトの「目印を外す書き方」の検査を、中から呼ばれた印にも広げる（代理の答えのお勧め。オーナーの言葉には無い）。
    - answer-by-agent（Gekidan）: 目印だけの呼び手（秘書など）の答えを受け付け、代理の答えとして渡し、答えた側（目印の値）を入口の記録に残す。`gekidan status` に「エージェントが答えた質問」を直し方つきで出す。
    - 答えるを inside-run-mark と分けたのは、inside-run-mark だけが入った時点で、目印だけの秘書の答えが本人の答え（`--by` の既定の `owner`）として残らないようにするため（inside-run-mark のメモ）。
  - **#65 の「Related」**（絶対パスで置かれなかった下書きが残らず、同じ見張りの中で書き直しも頼まれない）は、今回の行に入れていない（とりまとめ役の依頼のとおり）。
  - **前からあるチェックで直したもの**（41 個。どれも直す前の道具でも直したあとの道具でも通る形にしたので、「直すと落ちるようになる」ものは無い見込み）:
    - #65 の直しで期待が成り立たなくなる 37 個: 見本の `session-handoff` を強いモデルなしで回し、「merge してよい」やデーモンが入れることを見ていたもの。見本のいつもの検証待ち `session-handoff/s1-c1` が残るため。写しから `s1-c1` を除く準備（fix-verdict-all-auto の準備 H）を足した。fix-cwd-and-next の s2-c1、fix-files-across-commits の s1-c3・s2-c1〜s2-c3、fix-git-moves の s1-c1・s1-c4、fix-hints-new-and-inline の s1-c1・s1-c2・s2-c1・s2-c2、fix-review-hints の s1-c1〜s1-c3・s2-c1〜s2-c3、fix-tool-fresh の s2-c2・s2-c3、recheck-before-merge の s1-c1・s4-c1・s5-c1・s5-c2・s6-c1、watch-copy-fresh-records の s2-c1、daemon-auto-fix の s1-c2・s1-c3、daemon-auto-merge の s1-c1・s2-c1〜s2-c5・s3-c1・s3-c2、daemon-fix-rebuild の s1-c1、fix-verdict-unverified の s2-c1（要件 r6 も直した）。洗い出しは Sakka が別のエージェントに読ませ、要所を読んで確かめた。
    - 別の印で期待が成り立たなくなる 4 個: 目印 `DAIHON_AGENT` だけで断られることを見ていたもの。中から呼ばれた印も付けて打ち、出力に `DAIHON_AGENT` か `GEKIDAN_INSIDE_RUN` があることを見る形にした。gekidan-ask の s4-c1、gekidan-answer の s2-c1、gekidan-new-project の s2-c1、fix-queue-request の s1-c3。
    - 直した 41 個は検証待ちに戻る。新しい 5 本の after（fix-verdict-unverified・daemon-auto-merge・fix-queue-request・gekidan-answer・gekidan-new-project）も、そのあいだ「通った」でなくなるので、**修正ループを始める前に、強いモデルを使える見張りを 1 回回して、直した 41 個を確かめ直す**のがよい（直す前の道具で通る形なので、そこで通るはず）。
    - 気をつけて見るもの（洗い出しで迷いがあったもの。文は変えていない）: recheck-base-merged の s2-c1（判定の行に `session-start/s1-c2` と `落ちるようになった` が無いことを見る。fix-verdict-all-auto の r2 は対象のシナリオの通っていないチェックだけを並べるので崩れない見込み）、daemon-auto-merge の s2-c3（ページで「dev に入れる」を選んだあと。準備 H で全部通る形なので、daemon-merge-all-auto の条件を見ても見なくても同じ見込み）。
  - **答えが出た質問**（終わりのまとめの「Sakka からの質問（24 個）」の番号。12/6 の Q1〜Q37 とは別の番号）:
    - 1 番（#51 の範囲を、開発役が直した回にも広げるか）: 答えが出た。広げる。オーナー「名指ししたシナリオのチェックが検証待ちのまま残ったら、理由によらず『merge しない』にします」→ fix-verdict-all-auto。
    - 2 番（答える・新しいプロジェクト・順番待ちに入れる口も、目印の付いた所からは受け付けないか）: 答えが出た。目印 `DAIHON_AGENT` だけなら受け付け、断るのは中から呼ばれた印があるときだけ → inside-run-mark（順番待ちの口を同じ形にするのは、代理の答えのお勧め。変えないと秘書の「頼む」が中で断られるため）。
    - 12 番（`--dequeue` も目印の付いた所からは断るか）: 答えが出た。2 番と同じく、中から呼ばれた印があるときだけ断る → inside-run-mark（代理の答えのお勧めの読み）。
    - 22 番（入口は目印があれば値によらず断る形でよいか）: 答えが出た。別の印を足し、入口が断るのはその印があるときだけ → inside-run-mark。
    - 23 番（`gekidan answer` の `--by` の既定を本人にしてよいか）: 答えが出た。目印が無ければ今までどおり本人、目印があれば答えた側をエージェント（目印の値）として記録する → answer-by-agent（目印つきで `--by owner` をはっきり付けたら断るのは、代理の答えのお勧め）。
    - 19 番（Gekidan 自身でもデーモンに自動で入れさせるか）: オーナーの言葉「Gekidan 自身は、デーモンに自動で入れさせない形で OK です。当面は、いまのとおりあなたが入れてください」で答えが出た（とりまとめ役の依頼の 5 つには入っていなかったが、オーナーの言葉がそのまま当たるので書いた）。台本は変えない（daemon-auto-merge の r8 のまま）。
    - ほかの番号は、オーナーが読んでから別に答える（まだ答えは無い）。→ 2026-12-07（2 回目）に全部答えが出た（下）。
  - 2026-12-07（2 回目。とりまとめ役の依頼）: オーナーから、質問 24 個の全部への答えを含むくわしい答えが届いた。オーナーの言葉は各詳細の概要に写した。ここで「代理の答え」と書いたものは、とりまとめ役の読み（本人の言葉ではない）。
    - **オーナーの順**（tag の前にやること）: a. #65 の直し → b. 目印の整理（質問 2・12・22・23 と #64）→ c. 質問 4 の直し → d. gekidan の CI と build-info（質問 8・9）→ e. 本物での試し → f. 版上げ（0.2.0。Daihon を先に上げ、Kantoku・Sakka・gekidan をそろえる）→ main に早送り → tag。行との対応: a は fix-verdict-all-auto・daemon-merge-all-auto、b は inside-run-mark・answer-by-agent（と、オーナーの答え待ちの script-keep-inside-mark）、c は script-mark-reset、d は gekidan-ci・gekidan-build-info。e と f は台本の行にしない（f は今回は書いていない。あとで別に頼まれる）。
    - e（本物での試し）のオーナーの言葉「あなたが秘書の役として、目印を付けて入口を呼ぶ（例: DAIHON_AGENT=secretary-trial）。頼めること、答えが代理として記録されること、承認は断られることを、一緒に確かめてください。」。b の 2 本の形（目印だけなら頼める・答えは目印の値つきの代理の答え・承認は断る）は、これに合わせてある。
    - **直した行**: answer-by-agent（答えた側を `agent` から目印の値つきの `proxy` に、呼び名を「代理が答えた質問」に、#64 の `sakka answer` を一緒に。くわしくは詳細のメモ）。inside-run-mark・fix-verdict-all-auto・daemon-merge-all-auto は、前の回の形が言葉と合っていたので、概要のオーナーの言葉とメモだけを直した。
    - **足した行**（代理の答えの分け方のとおり。1 本を小さく）: script-mark-reset（c）、gekidan-ci（d の CI）、gekidan-build-info（d の build-info）。
    - **並びを変えた**: answer-by-agent を script-keep-inside-mark の前に動かした（オーナーの b の 2 本を続けて回すため。Sakka の案）。script-keep-inside-mark は c の script-mark-reset のすぐ前（c が中から呼ばれた印も同じに扱えるように）。
    - **前からあるチェックで直したもの**（2 個）: script-keep-mark の s2-c1 と script-keep-inside-mark の s1-c2。どちらも「印を外すスクリプトのチェックの記録の `at` が控えと同じ」を見ていて、質問 4 の答え（検証待ちに戻す）で崩れるので、「記録が `failed` ではない」に直した（直す前の道具でも、script-mark-reset のあとの道具でも通る形）。script-keep-mark は通っていたので、s2-c1 が検証待ちに戻る。強いモデルを使える見張りで確かめ直す（前の回の 41 個と一緒に回せばよい）。
    - **前の回の「聞きたかったこと」7 つ**: 6 つめ（#64 を tag の前に直すか）は、オーナーの言葉で答えが出た（answer-by-agent で一緒に直す）。ほかの 6 つは**オーナーの答え待ち。お勧めで進めている**（とりまとめ役の代理回答）: 1 つめ（人の確認は判定に数えない。fix-verdict-all-auto の r6）、2 つめ（デーモンの条件を満たさなかった回は「merge しない」と同じ扱い。daemon-merge-all-auto の r2）、3 つめ（`kantoku auto-fix` の書き換えは今までどおり `DAIHON_AGENT` で断る。inside-run-mark の r7）、4 つめ（見張りの強いモデルには中からの印を付けない。inside-run-mark のメモ）、5 つめ（代理が答えた質問は直近 7 日。answer-by-agent の r7）、7 つめ（script-keep-inside-mark を tag の前に入れる）。
  - **答えが出た質問**（終わりのまとめの「Sakka からの質問（24 個）」。2026-12-07（2 回目）に 24 個とも答えが出た）。オーナーの言葉「下に書くもの以外は、全部お勧めどおりです。」:
    - 1 番: 広げる（確認 2 のとおり）→ fix-verdict-all-auto（前の回のまま）。
    - 2・12・22 番: 断る条件を変える。中から呼ばれた印を足し、入口の「頼む・答える・作る」と `kantoku fix --enqueue`・`--dequeue` が断るのはその印があるときだけ。`DAIHON_AGENT` だけなら受け付ける。`daihon check`・`daihon approve` は今までどおり `DAIHON_AGENT` で断る → inside-run-mark（前の回のまま。順番待ちの口も、代理の答えのお勧めからオーナーの言葉になった）。
    - 3 番: README の CI の印は `branch=main` のまま（お勧めどおり）。台本は変えない。
    - 4 番: いいえ。目印を外すスクリプトで取った「通った」は当てにせず、検証待ちに戻す（お勧めと違う答え）→ script-mark-reset。
    - 8・9 番: tag の前に、gekidan を CI でビルドしてテストすることと、gekidan に build-info を持たせて「道具がいまのソースと同じか」に入れること。Quick start の 4 行には入れない（8 番はお勧めと違う答え）→ gekidan-ci・gekidan-build-info。
    - 23 番: 既定が本人なのは OK。`DAIHON_AGENT` があるときは `--by` によらず目印の値つきの代理の答えとして記録し、`--by owner` は断る。`sakka answer` も同じ形にして #64 を一緒に直す。`gekidan status` に「代理が答えた質問」を出す → answer-by-agent（直した）。
    - 11・16・20・24 番: はい。新しい行は tag のあとでよく、16 がその中で最初 → グループ「v0.2.0 のあと」に未詳細で置いた。16 は cli-usage-limit（先行調査 cli-usage-limit-exit つき、P2。お勧めどおり）、11 は status-spike-decisions、24 は brief-changed-ids、20 は view-daemon-card-words（お勧めの「使ってみてから」に合わせて P3）。並びは 16 → 11 → 24 → 20（16 が最初はオーナー、残りの並びは Sakka の案）。
    - 19 番: Gekidan 自身はデーモンに自動で入れさせない（確認 4。前の回のまま）。
    - 5・6・7・10・13・14・15・17・18・21 番: お勧めどおり＝いまの作りのまま。台本は変えない。
    - 確認 1（版は 0.2.0）・確認 5（本物での試しはやる）: 台本の行にしない（オーナーの順の e・f）。
  - **tag のあとの行**（未詳細）: cli-usage-limit の `third-party-app` は、本物の開発役の CLI（他社のアプリ）の挙動に頼るため。先行調査 cli-usage-limit-exit の期限 2026-12-14 は Sakka の仮決め（1 週間後）。上限に当たった日にしか試せないので、期限は延ばしてよい。ほかの 3 本はリスクフラグの条件に当たらない。
- 本物での試しのあと（v0.2.0 の前に）: 2026-12-07（夜。とりまとめ役の依頼）。オーナーの順の e（本物での試し）で見つかった小さな不具合のうち、オーナーが tag の前に直すと決めたもの。オーナーの言葉は各詳細の概要に写した。ここで「代理の答え」と書いたものは、とりまとめ役の読み（本人の言葉ではない）。
  - **行の分け方**（代理の答えの見立て 2〜3 本のとおり 3 本。Sakka の判断）:
    - proxy-answer-choice（Gekidan）: 依頼の 1（代理が答えた質問に選んだ中身）と 3（頼んで足した行から答える前の回の分が消える）。どちらも入口の控えと `gekidan status` の出方の直しで、オーナーには「1 と一緒に直す」と伝えてあるため 1 本にした。
    - enqueue-check（Kantoku）: 順番待ちに入れられるかを、入れずに確かめる口 `kantoku fix --enqueue <シナリオ> --check`。入口は台本を自分で読まない決まり（gekidan-status の r8）なので、入れられるかを決める規則を入口に写さず、Kantoku の入れる口と同じ規則で答える口を足した（代理の答えの「要るなら Kantoku の側に、書き込まずに確かめる口を足す行にしてよい」）。Kantoku の直しを先に `dev` に入れるため、別の行にした（fix-queue-reason と fix-queue-request を分けたのと同じ理由）。
    - status-enqueue-ready（Gekidan）: 依頼の 2。`gekidan status` に、いま順番待ちに入れられる行を、入れるコマンドつきで出す。
  - 作る順は一覧の並びのとおり 1 本ずつ（proxy-answer-choice → enqueue-check → status-enqueue-ready）。status-enqueue-ready は、頼んで足した行の全部の回を拾う proxy-answer-choice のあとにした（答える前の回で足した行を候補から落とさないため）。
  - 承認したら自動で順番待ちに入る形は、オーナーの言葉どおり tag のあとの GitHub の Issue にする（台本の行にはしていない）。
  - 前からあるチェックの文は変えていない。3 本とも、前からあるチェックの期待（`changes` に `+ session-rename` がある、`proxy_answers` の `summary` と `next` に `gekidan ask app` がある、など）を崩さない形にした。
  - `env -i` の扱いは書いていない（オーナーの条件「実際に引っかかったら」に当たらなかった）。版上げ（0.2.0）も今回は書いていない。
- 版を 0.2.0 に上げる（daihon-version-up・gekidan-version-up・version-set-pin）: 2026-12-08（未明。とりまとめ役の依頼）。オーナーの言葉「版は 0.2.0 にしてください。」「f. 版上げ（0.2.0。Daihon を先に上げ、Kantoku・Sakka・gekidan をそろえる）→ main に早送り → tag。」。ここで「代理の答え」と書いたものは、とりまとめ役の読み（本人の言葉ではない）。
  - 0.1.1 のときの 2 行を、新しい行にせず 0.2.0 に書き直した（同じことを確かめる行を 2 組持たないため。代理の答えのとおり）。グループ「v0.1.1 の前に」から、このグループに移した（作る順が一覧の並びで決まるため、本物での試しの直しのあとに置いた）。0.1.1 のときの経緯は各詳細のメモに残している。
  - gekidan の版は別の行 gekidan-version-up にした（Daihon に依存せず、直すリポジトリも違うので 1 本を小さくした。Sakka の判断。代理の答えは「任せる」）。4 つの版がそろうことは、gekidan-version-up が Daihon の版と比べ、version-set-pin が Kantoku・Sakka と指す Daihon の commit の版を比べることで見る。
  - 修正ループは 3 本: daihon-version-up（Daihon）→ とりまとめ役が Daihon の dev に入れて push し、CI が通る → gekidan-version-up（Gekidan）→ version-set-pin（Kantoku と Sakka）。after は 0.1.1 のときのオーナーの指示に合わせて付けていない。
  - 直した前からあるチェックは 2 つだけ: daihon-version-up/s1-c1 と version-set-pin/s2-c1（版の下限を `0.1.1` から `0.2.0` にした）。どちらも直す前の版では落ち、上げたあとは通る。ほかに本物の版（`0.1.1`・gekidan の `0.1.0`）を期待に書いたチェックは無かった（Sakka が全部のチェックの行を探した。fix-tool-fresh などの `0.1.0` は試験用の偽の道具の版。sakka-agent-mark・script-keep-mark・dev-everywhere・fix-queue-reason・fix-queue-request の `0.1.1` は概要かメモの経緯なので直していない）。
  - `main` への早送りと tag（`v0.2.0`）は台本に書かない（とりまとめ役の依頼。オーナーの OK をもらって、とりまとめ役が行う）。
- v0.2.1 を出す（yanked-crates-swap・daihon-version-up・gekidan-version-up・readme-v021-note・version-set-pin。example-deadline-steady を先に作る）: 2026-12-10（とりまとめ役の依頼。オーナーの言葉は各詳細のメモにそのまま写した。本人の答え）。
  - 版上げの 3 本は、0.2.0 のときの決まり（同じことを確かめる行を 2 組持たない）に合わせて、新しい行にせず 0.2.1 に書き直した。変えたのは各行の説明・要件の版・チェックの下限（`0.2.0` 以上 → `0.2.1` 以上）だけ。0.2.0 のときに確かめた記録は、下限を変えたチェックだけが検証待ちに戻る。
  - 取り下げられた版の入れ替えは 1 本（yanked-crates-swap）にした。Kantoku と Sakka の指す Daihon の commit を動かさないので、push を待つ所が無く、4 つのリポジトリを 1 本の修正ループで作れる。指し直しは version-set-pin の 1 回だけ（0.2.1 にした Daihon の commit に合わせる。Sakka の判断。依頼では「2 と 3 のどちらでもよい」）。
  - README の 1 行は readme-v021-note にした（版上げとは確かめる中身が違うので別の行。Gekidan の README だけ。ほかの README に書くかは聞きたかったこと）。
  - after は、yanked-crates-swap と readme-v021-note に example-deadline-steady を付けただけ（yanked-crates-swap の確かめはテストを回すので、見本の期限の直しが入るまで落ちる。readme-v021-note は書く中身がその直しを指す）。版上げの 3 本には、前と同じく付けていない。
  - `main` への早送り、タグ（`v0.2.1`）、Gekidan の `dev` のサブモジュールの指し直し、4 つの `cargo audit` の報告は台本に書かない（とりまとめ役が 4 つの `dev` の CI が通ったところで表を出し、オーナーの OK を待つ）。
- v0.2.1 を出す（Issue #90・#91。ci-catch-failure・sakka-prompt-in-file・readme-v021-note への書き足し）: 2026-12-10（とりまとめ役の依頼。オーナーの言葉は本人の言葉で、とりまとめ役が取り次いだ。各詳細のメモにそのまま写した）。
  - 再発を止めるチェックは、別の行にせず、それぞれの行に入れた（Sakka の判断）。CI の設定の見分けは ci-catch-failure の s1-c1、指示の大きさのテストは sakka-prompt-in-file の s3-c1（テストが効くことを、既定を戻した写しで落ちることで見る）。
  - 指示の渡し方は「全文はプロジェクトの実行時ディレクトリの下のファイル、引数は短い文」（Sakka の判断。理由は sakka-prompt-in-file のメモ）。claude の本物で確かめる先行調査 agent-read-prompt-file を先に回す。codex と agy は試せないので仮決め（代理の答え。オーナーの追認待ち）。
  - 大きすぎる自分のテンプレートは、どの OS でも起動する前に止める（代理の答え。仮決め。オーナーの追認待ち）。
  - オーナーは、ci-catch-failure と sakka-prompt-in-file を CI が赤いあいだに入れることを認めている（各詳細のメモ）。Sakka の CI が赤くなるのを見るのは、とりまとめ役（チェックにしない）。
  - Daihon の CI の設定だけが変わっても、Kantoku と Sakka の指す Daihon の commit は指し直さない（Sakka の判断。ci-catch-failure のメモ）。
  - Kantoku の同じ形（指示の全文を 1 つの引数で渡す）は、この回では書かない（オーナーが v0.2.1 に入れるかを決める）。
- tag の前に README を足す（readme-tag-notes）: 2026-12-08（とりまとめ役の依頼。オーナーの言葉は詳細のメモにそのまま写した）。
  - 1 本にした（どちらも Gekidan の 2 つの README を直すだけ。Sakka の判断。代理の答えは「任せる」）。版上げの 3 本とは直すファイルが重ならないので after で縛らない。after は、書く中身の土台になる readme-own-project（Project status の 3 つの並び）と gekidan-new-project（入口の説明の節）。
  - Project status は 4 つ目の並びを足さず、やったことを `Tried once by hand:` の並びに、まだ見ていないことを Not verified yet の並びに 1 項目ずつ足す形にした（readme-own-project の s1-c1 が並びの数をちょうど 3 つと見ているため。代理の答えの「まとまりを 1 つ足す」とは違う形）。
  - 前からあるチェックの文は変えていない。
- tag の前に serde_json と README を直す（serde-json-bump・serde-json-pin・readme-ci-facts）: 2026-12-08（とりまとめ役の依頼。オーナーの言葉は各詳細のメモにそのまま写した）。ここで「代理の答え」と書いたものは、とりまとめ役の読み（本人の言葉ではない）。
  - 3 本は代理の答えの分け方のとおり。serde_json は、直すリポジトリと作れる順で 2 本に分けた（Daihon と gekidan は今すぐ作れる。Kantoku と Sakka は、Daihon の直しを push したあとでないと `Cargo.lock` を更新できない）。README は 1 本。
  - after は、serde-json-pin に serde-json-bump を付けていない（版上げのときの daihon-version-up と version-set-pin に合わせた）。先に回すと serde-json-pin の s1-c2 が落ちるので、順番待ちには serde-json-bump を入れて push したあとに入れる。readme-ci-facts の after は、直す項目を足した readme-tag-notes だけ（linux-ci-pass は止まっているので after にしない）。
  - 前からあるチェックの定義は変えていない（version-set-pin・daihon-version-up・gekidan-version-up・readme-tag-notes・readme-own-project・readme-english・linux-ci-pass）。どれも、直したあとも今の定義のまま通る見込み（くわしくは各詳細のメモ）。
  - 「ここに書いたもの以外の変更は混ぜない」（オーナー）は、チェックにせず、作る側への決まりとして各詳細のメモに書いた。とりまとめ役が merge の前に差分を読んで確かめる（代理の答えのとおり）。決まった commit と比べるチェックにすると、次に依存や README をわざと直したときに落ちるため。
  - `main` への早送り、tag、Gekidan の `dev` のサブモジュールの指し直し、`cargo audit` の報告は台本に書かない（とりまとめ役が行う）。
- view-ask: 2026-12-04（朝。オーナー）。オーナーの言葉は詳細のメモにそのまま写した。作るのは公開の線のあと。`multi-machine` は browser-view と同じく Air のブラウザから使うため（先行調査は browser-view-access を共有）、`third-party-app` は読むだけであることと続けての質問がエージェントの CLI の挙動に頼るため（先行調査 ask-agent-readonly を足した。期限 2027-01-08 は Sakka の仮決め）。詳細は着手より早く書いたので、作る直前に読み直す。
- readme-ci-badge・ci-result-record（2026-12-09。linux-ci-pass から分けた。分け方は代理の答え）: どちらも未詳細。
  - readme-ci-badge: 作るのは Kantoku と Daihon の README の先頭に CI の印を足すこと（Sakka にはもうある）。印にどのブランチを付けるかをオーナーに聞いているので、答えが来てから詳細を書く。`third-party-app` は、印の画像が GitHub の表示に頼るため（印が passing を返すかは linux-ci-pass の s3-c2 で見る）。先行調査は headless-linux（可）を共有する。この行のチェックは、作業中のフォルダの README を読む形で書く（push の前に通るように）。
  - ci-result-record: linux-ci-pass の r6（CI の run を根拠にした結果を、人の確認とも強いモデルの確認とも見分けがつく形で、run の URL つきで記録する口）。だれが、どのコマンドで記録するか（人が run の URL を渡して打つのか、Kantoku が run を読んで付けるのか）が決まっていないので、オーナーに形を聞いてから詳細を書く。形式の仕様と共通の部品に足すなら、Daihon を直す行と、Kantoku・Sakka の指す commit を指し直す行の 2 段に分ける見込み（originals-one-place と同じ）。リスクフラグは、形が決まったら当てはめ直す（Kantoku が GitHub の run を読むなら `third-party-app`）。
- linux-leftover-check（2026-12-09。とりまとめ役の依頼。要件とチェックの案は代理の答え）: kantoku-ci-test を入れて push したら、Kantoku の CI のテストの job が Linux で 2 本落ちた。その直しの行。Kantoku の dev が赤いあいだは Kantoku を変えるほかの行を入れられないので、先に作る（P1。一覧で kantoku-ci-test のすぐ下に置いた）。`third-party-app` と先行調査 headless-linux（可）は kantoku-ci-test に合わせた（直ったかが分かるのは GitHub Actions の Linux の run だけのため）。push のあとの CI の run は linux-ci-pass が見るので、linux-ci-pass の after にこの行を足した。くわしくは詳細のメモ。
- portable-scripts の組み直し（2026-12-09。とりまとめ役の依頼。分け方は代理の答えをもとにした Sakka の判断）: 作る所の 3 本のうち、script-os-rule（r5 の中身）と skill-os-rule（r4 の中身）は修正ループで作れる。リポジトリが違うので 2 本にした（script-env-i-keep-marks と skill-env-i-form と同じ分け方）。互いに after で縛らない（どちらも文を足すだけで、先に入っても困らない）。own-scripts-no-mac-tools（r1〜r3・r6 の中身）は、直すのがチェックの文（Sakka）と再実行用スクリプト（見張りの強いモデル）だけなので、修正ループでは作れない。未詳細で置き、やり方は portable-scripts の詳細のメモに書いた。3 本ともリスクフラグの条件に当たらない（portable-scripts と同じく、文字列と手元の macOS の見張りで確かめる）。P2 は portable-scripts に合わせた。after の first-verify・write-script は、上に足す土台（強いモデルがスクリプトを書く作り、Sakka がチェックの文を書く作り）を示すためのもので、どちらも通っている。
- own-check-gekidan-target（2026-12-09。オーナーの言葉は詳細のメモにそのまま写した）: P1 は代理の答えのお勧めのまま（判定の出し直しが減る）。置き場所は、オーナーの「順の 7 のあとに 1 本」のとおり、順の 7 の 5 本（copy-link-build-only → stale-on-testbed → first-verify → linux-ci-pass → portable-scripts）のあと。portable-scripts を分けた 3 本のうち own-scripts-no-mac-tools より先に作るかは、聞きたかったこと。リスクフラグの条件にはどれも当たらない。
- sakka-writing-mark・daemon-wait-sakka・status-sakka-writing（2026-12-09。Issue #81。とりまとめ役の依頼。オーナーの言葉は各詳細の概要に写した）: いまの守りは片方向（Sakka はデーモンが回しているあいだ断るが、デーモンは Sakka を見ない）なので、逆の向きの印を足す。直すリポジトリごとに 3 本に分けた（Sakka の判断。sakka-busy-refuse と daemon-auto-fix を分けたのと同じ理由）。印の形は書く側の Sakka が決め、Kantoku と入口は読むだけ（`daihon-core` には入れない）。置いた場所は readme-ci-badge のすぐ上（オーナー: その 2 本より前）。3 本ともリスクフラグの条件に当たらない。同じプロジェクトで Sakka が 2 つ同時に書くときに断るかは、この 3 本に入れていない（聞きたかったこと）。
- Issue #82 と #84 の行（2026-12-09。とりまとめ役の依頼。事実はとりまとめ役が確かめたもので、本物のプロジェクトの名前と中身は書いていない）: 置いた場所は、オーナーの「#81 の次」のとおり #81 の 3 本のすぐ下。#82 の 4 本は Issue の案ごとに分けた（Sakka の判断）。after は本当に要るものだけにした: script-path-retry は script-reject-keep-draft のあと（打ち切ったときに下書きが残る形の上に足す）、fix-unplaced-not-failed は script-path-retry のあと（書き直しても置かれなかったときだけが「確かめられなかった」になるため）。script-path-after-var は単独で作れるので縛らず、作る順は一覧の並びで決まる。decision-merge-baseline も #82 の行とは直す所が重ならないので縛らない。
  - fix-unplaced-not-failed は未詳細。「置かれなかったので確かめられなかった」回を、デーモンの 3 回の数に入れるか（入れないなら、台本の側の詰まりとして知らせる）を、オーナーに聞いてから詳細を書く（聞きたかったこと）。
    - 2026-12-09（あと）: とりまとめ役の**仮の答え**（代理の答え。オーナーの今夜の決まり「お勧めで進める」にもとづく。オーナーがあとで見直す）「お勧めのとおり入れない。台本の側の詰まりとして 1 回だけ知らせる。数に入れる・入れないを設定で切り替えられる作りにする（既定は入れない）」をもとに詳細を書いた。調べ役の行の質問 2（3 回を待たずに止めるか）はこの行に入れていない。くわしくは詳細のメモ。
  - 5 本ともリスクフラグの条件に当たらない（1 台の機械の中の、見張りの検査・出力とデーモンの状態。decision-merge-baseline はページを使うが、確かめは同じ機械の `curl` で行う）。チェックは、偽の強いモデル・偽の開発役・試し用の状態フォルダで回し、本物のモデルは呼ばない。足したチェックは、どれも直す前の道具で落ちる形にした（各詳細のメモ）。
  - decision-merge-baseline の原因について、Sakka がソースを読んだ見立ては、とりまとめ役の事実と 1 つ違う（自動で入れる道も控えを新しくしていない見込み）。くわしくは詳細のメモ。
- 詰まったときの調べ役（2026-12-09。とりまとめ役の依頼。オーナーの言葉は依頼に写されたもの。見本の件の事実はとりまとめ役が確かめたもので、本物のプロジェクトの名前と中身は書いていない）: 今回は行と質問まで。詳細はオーナーが行の一覧と質問を読んで、作り始めると決めてから書く。順番待ちには入れない。
  - オーナーの言葉（要点）: デーモンが行を止めたとき（同じ行が続けて通らなかったとき）に原因を調べ、結果を詰まりのカードに付ける役。秘書やほかのプロダクトでも使えるよう Kantoku に置く。原因を道具の側・台本の側・製品の側・環境の 4 つに根拠つきで仕分け、見立て・根拠・確かめ方・直す先・入口から頼む文の案の型で書き、直す前のコードで落ちるチェックの案で終える。読むだけで、ファイルを書かず、プロジェクトの外の設定や資格情報のファイルを読まない。仕分けつきで記録を残し、同じ種類が続いたら分かるように出す。最初の段は Claude Code だけ、次の段は設定で有効にしたエージェントに別々に読ませ、一致すれば採用、割れたら分ける確かめか違いをそのまま見せる。反論か取り下げを書く回を 1 回だけ足せる形にし、自由な話し合いにはしない。次の段は agy と codex のサインインと、机の先行調査のあと。#82 を先に入れる。順は #81 と #82 のあと。
  - **行の分け方**（Sakka の判断）: 足りない記録を先に 2 本（stuck-same-reason・stuck-materials）、調べ役の本体は手で呼ぶ口（investigate-command。秘書からも呼べる口で、偽の調べ役で確かめやすい）とデーモンから呼ぶ所（daemon-investigate）に分けた。仕分けの記録（stuck-cause-repeat）は最初の段の結果を数えるので、そのあと。次の段は 2 本（複数で調べる・反論の回）で、最初の段の 2 本と先行調査 investigator-multi-agent のあと。
  - **調べるのに足りない記録**（オーナー: 行を書くときに挙げる）:
    - #82 の分（もう行がある）: 置かれなかった下書き・当たった行 → script-reject-keep-draft。「置かれなかったので確かめられなかった」と「落ちた」の区別 → fix-unplaced-not-failed。
    - #82 のほか（今回足した）: 前の回と同じ理由かどうか → stuck-same-reason。行を止めたときに、各回の頼み（`.kantoku/tasks/`）・試行の記録・見張りの記録・判定の行・置かれなかった下書き・その回に使った道具の作ったときの commit がどこにあるかの一覧 → stuck-materials。いまは調べる人が時刻とシナリオの名前から記録を探し当てるしかなく、その回の道具の commit がどこにも残らないので、「古い道具」の見分けができない（Sakka の見立て。詳細を書くとき、Kantoku のいまの記録を読んで確かめ直す）。
    - 環境（サインイン・使用量の上限）の材料は、worker-error-text（CLI がエラーとして出した文）で残る見込みなので、行を足していない。
  - **いつ呼ぶか**（案。決めきれないので聞きたかったこと）: 呼ぶ時点はデーモンの設定で選べる形にする。Sakka の案の既定は、行を止めたとき（オーナーの言葉）と、入れられずに終わった 1 回め（見本の「1 回めのあとに何が出ていたはず」に合わせる）。同じ理由で 2 回めのときは、1 回めで調べていれば呼ばない（材料が同じため）。判断待ちのときは既定で呼ばない（落ちたのではないため）。手では、いつでも呼べる（investigate-command）。
  - **呼び出しの数の上限**（案）: 最初の段は、1 回の調べにつきモデルの呼び出し 1 つ、時間の上限 10 分（investigator-readonly の秒数で決め直す）。プロジェクトごとに 1 日の上限（既定 6）を持ち、修正ループの 1 日の本数の枠とは別に数える。次の段は、有効にしたエージェントの数まで、反論の回を足したらその倍まで。
  - **結果を残す所**（案）: 全文は実行時の置き場 `.kantoku/investigations/`（git に入れない。伏せ字にしない材料も含むため）。詰まりのカードには、Kantoku が詰まりの発見を置くときに、見立て・直す先・頼む文の案・チェックの案を、伏せ字にして発見の説明と案に入れ、原因の印（4 つのどれか）を発見に持たせる。一度置いた発見は書き換えない決まりなので、デーモンから呼ぶときは調べ終えてから発見を置く（調べが時間切れや失敗なら、調べの結果なしで今までどおり置く）。この形なら Daihon のページは変えなくてよい見込み（詳細を書くときに確かめる）。
  - **同じ種類が続いたとき**（案）: 原因の印と細かい種類（例: 置く前の検査の当たりすぎ）を発見から数え、同じプロジェクトで同じ細かい種類が 2 回め以上なら、カードに「同じ種類が n 回め（前の発見の id）」の 1 行を出し、一覧で原因ごとの数を見られるようにする。発見から数えるので git に残り、別の機械でも同じになる。プロジェクトをまたぐ数（`gekidan status`）は、使ってみてから。
  - **リスクフラグ**: investigate-command・daemon-investigate・investigate-multi・investigate-rebuttal の `third-party-app` は、読むだけであること・読める範囲を出ないこと・確認で止まらないことが、エージェントの CLI（他社のアプリ）の挙動に頼るため（view-ask と同じ扱い）。モデルに頼ること自体ではない。先行調査は最初の段が investigator-readonly（期限 2026-12-16 は Sakka の仮決めで 1 週間後）、次の段が investigator-multi-agent（期限 2027-01-08 は Sakka の仮決め。サインインのあとに回す）。stuck-same-reason・stuck-materials・stuck-cause-repeat は、1 台の機械の中の記録とデーモンの状態なので、どの条件にも当たらない。
  - 「机の先行調査」が何を指すかは分からなかった。investigator-multi-agent の after だけを書き、ほかの先行調査は作っていない（聞きたかったこと）。サインインは人がする準備なので行にせず、investigator-multi-agent の試し方に書いた。
  - テストでは本物のモデルを呼ばず、偽の調べ役（決めた結果を返すコマンド）で確かめる。足すチェックは直す前のコードで落ちる形にし、OS に依存するコマンドは避ける（詳細を書くときの決まり）。
  - 開発役の要約の原因の欄（`KANTOKU_CAUSE`）に道具の側と環境を足すかは、今回の行に入れていない（調べ役の仕分けと二重になるため。要るなら別に頼まれてから）。
  - **見本**（12/9 の件。あるプロジェクトの最初の行）: 5 つの自動のチェックのうち 1 つの再実行用スクリプトが、チェックの文が一時フォルダの下に `home` というフォルダを作る書き方だったため、`"${d}/home/<名前>"` の `}` のあとがホームディレクトリの絶対パスとして置く前の検査に当たり、3 回とも置かれなかった。開発役は「製品」と報告し、デーモンは 3 回で行を止めた。原因は Kantoku のソース（置く前の検査）を読んで分かった（道具のソースはプロジェクトの外にあるので、読める範囲に入れるかは聞きたかったこと）。この機能があれば、1 回めのあとに次が出ていたはず:
    - 仕分け: 道具の側（置く前の検査の当たりすぎ）
    - 根拠: 見張りの記録の「置かなかった」の行と、置かれなかった下書きの当たった行（伏せ字で）
    - 確かめ方: その 1 行だけのスクリプトを置く前の検査に通すと、絶対パスと出る
    - 直す先: すぐはチェックの文のフォルダの名前（台本。Sakka に頼む）。もとは道具の検査（script-path-after-var）
    - 頼む文の案: 「その行の 5 つめのチェックの文の一時フォルダの下のフォルダの名前を、home 以外に変えてほしい」
    - 直す前のコードで落ちるチェックの案: 「`${d}/home/x` を含むスクリプトが、置く前の検査に当たらない」
    - 見通し: 同じ理由で、もう 1 回回しても通らない。直すまで、この行を回さないほうがよい
  - **2026-12-10: オーナーの答え**（本人の答え。とりまとめ役の依頼に写されたもの）「質問 8 つは、全部お勧めのとおりでかまいません。8 は、あなたの読みで合っています（「エージェントごとの先行調査のあと」と書く）。最初の段（順 1〜5）の詳細を書いて、作り始めてください。」
    - 1〜7 はお勧めのとおり: いつ呼ぶか（行を止めたときと、入れられずに終わった 1 回め）、同じ理由で 2 回めで止める、上限（1 回の調べにつき 1 呼び出し・10 分まで・プロジェクトごとに 1 日 6 回まで）、読める範囲に道具のソースを入れる（読むだけ。場所は設定で渡す）、最初の段では再現の手順を走らせない、全文は `.kantoku/investigations/` でカードには伏せ字の見立てと原因の印、同じ細かい種類が 2 回め以上ならカードに 1 行。どれを、どの行の要件にしたかは各詳細のメモ。
    - 8（「机の先行調査」）: とりまとめ役の読みのとおり、別のプロジェクト（非公開）の側の、エージェントごとの先行調査を指す。公開の台本には、そのプロジェクトの名前を書かない。`after` には台本の中の id しか書けないので、次の段の 2 本の行に `tags: エージェントごとの先行調査のあと` を書き、先行調査 investigator-multi-agent の背景の「机の先行調査」を同じ言葉に直した（Sakka の判断）。次の段を作り始めるときに、とりまとめ役がその先行調査が済んだかを確かめる。
    - 最初の段で足りている所と残っている所は、Kantoku の `dev` のソースを読んで確かめ直した（stuck-materials のメモ）。前の回の見立てのうち、「その回に使った道具の commit がどこにも残らない」は、判定の `tools` に一度は出るが上書きで消える、が正しかった。あわせて、デーモンが行を止めても詰まりのカード（発見）が置かれていないことが分かったので、stuck-materials の要件に入れた。
  - **見本に足した新しい例**（2026-12-10。とりまとめ役が渡したもの。形だけで、本物のプロジェクトの名前と中身は書いていない）。調べ役の頼みの文の短い例と、材料の選び方（investigate-command のメモ）に使った:
    - 例 2（台本の側）: 2 つの行のチェックが文の書き方でぶつかっていた（前からある行は「判定の行にチェックの名前が出る」、新しい行は「その名前と『落ち』が同じ行に無い」）。開発役は片方を通すともう片方を落とし、2 回「merge しない」になった。直す先は新しい行のチェックの文。
    - 例 3（開発役のはみ出し）: チェックの準備が直す前の製品では最後まで進まない形だったので、開発役がチェックを通すために要件に無い製品の動きを足した。判定は通りうるが、差分を読まないと見つからない。仕分けは台本の側（チェックの準備）で、あわせて「開発役の変更に、要件に無いものがある」と言える（答えの型の `overreach`）。
    - 例 4（環境・時間）: 日付が変わっただけで見本の先行調査の期限が過ぎ、テストとチェックが落ち始め、どの行の判定も「新しく落ちたチェックがある」になった。仕分けは道具の側（見本とテストが日付に頼っている）。コードが変わっていないのに日付をまたいで落ち始めたことは、回の記録の HEAD と時刻（stuck-materials）と、ほかの行の回の記録（investigate-command の材料）で見える。
    - 例 5（外の様子を見に行くチェック）: CI の結果を外に見に行くチェックが台本全体の見張り直しに入っていて、CI が赤いあいだ、どの行の判定も「merge しない」になり、その CI を直す行そのものも入れられなくなった。仕分けは台本の側（チェックの形）。
  - **2026-12-10（あと）: カードに入れるものを縮めた（とりまとめ役の仮決め。2026-12-11 にオーナーが追認した）**: 先行調査 investigator-user-memory が決められずに終わったため、オーナーの答えの「カードには伏せ字の見立てと原因の印」のうち、見立ての文をカードに入れるのを止め、原因の印・細かい種類・全文の場所だけにした（daemon-investigate）。見立てと頼む文の案をカードに戻すのは新しい行 investigate-card-text（先行調査の結果を待つ）。理由と、オーナーに聞くことは daemon-investigate のメモ。investigate-card-text の `third-party-app` は、ユーザーの CLAUDE.md を読み込まないことが Claude Code（他社のアプリ）の挙動に頼るため。使う人は solo-dev（別の Mac のページで詰まりのカードを読み、だれに何を頼むかを決める場面）。
- v0.2.1 のあと: 2026-12-11（1 時台）。とりまとめ役の依頼で、オーナーの答え（取り次ぎ）から 2 本を詳細つきで足した。どちらも v0.2.1 には入れない。作る順はとりまとめ役が決める（とりまとめ役の考え: gekidan-answer-stdin は別のプロジェクトが待っているので早め、spike-undecided-keep-box は急がない）。
  - gekidan-answer-stdin（P1）: 使う人は solo-dev（ファイルを書かない決まりのエージェントに答えを取り次がせる場面）。口の形 `--text -` は Sakka の判断（頼むほうの `-` と揃う）。リスクフラグの条件にはどれも当たらない。
  - spike-undecided-keep-box（P2）: 使う人は solo-dev（人が実機で見る先行調査で、箱を受け取って自分で結果を記録する場面）。Issue #94 の 1 つめの案。決められなかった回の箱を、設定が有効なら箱だけ commit するのは Sakka の判断（Issue #77 と同じく、デーモンが残った箱で待たないため）。spike-run-commit の r6 と s3-c1 を合わせて直した。人が見る先行調査を待っているものの一覧に出す案（Issue の 2 つめ）は入れていない。リスクフラグの条件にはどれも当たらない。
- 2026-12-11（3 時台）: linux-ci-pass が通った（11/11）ので、12/9 のメモの宿題の行を足した（とりまとめ役の依頼。事実だけで、質問は増やさない形）。
  - readme-linux-ci-passed（P1）: 使う人は solo-dev（Gekidan の README で、確かめ済みの所とまだの所を読む場面。readme-own-project と同じ）。作る行で、開発役が両方の README の 1 項目を直す。あわせて readme-ci-facts の r4・s1-c3 を、通ったあとの事実に合わせて直した（s1-c3 は検証待ちに戻り、直す前の README で落ちる）。after は linux-ci-pass だけにした（readme-ci-facts は s1-c3 が検証待ちに戻るので、縛ると着手できない）。P1 は readme-ci-facts と同じ。リスクフラグの条件にはどれも当たらない（手元の README を読むだけ）。
  - own-scripts-no-mac-tools の詳細も書いた。作るのは Sakka（browser-view のチェックの文）と見張りの強いモデル（スクリプトの作り直し）で、修正ループの順番待ちには入れない。くわしくは詳細のメモ。
- 順 8: 2026-12-11（8 時台）。とりまとめ役の依頼で、Issue #92 を直す行を詳細つきで足した。ほかの順 8 の Issue（#88・#89・#93 など）は、この回では書いていない（オーナーが順を決めてから）。
  - kantoku-prompt-not-arg（P1）: 使う人は solo-dev（修正ループや見張りを Linux の機械でも回す場面）。Sakka の #91（sakka-prompt-in-file）と同じ問題の Kantoku の側。渡し方はオーナーの言葉どおり先行調査 kantoku-agent-prompt-input で確かめてからオーナーが選ぶので、要件はどの形でも当てはまるように書き、r2 は選んだあとに書き直す。再発を止めるテスト（名前に `arg_size`）は同じ行に入れた（Sakka の判断。直しと同じ回で入れないと、直しの証拠にならないため）。after に sakka-prompt-in-file を入れたのは、オーナーの「#91 の形が決まってから」による。リスクフラグは third-party-app だけが当たる（他社の CLI の受け取り方に頼る）。くわしくは詳細のメモ。
  - 先行調査 kantoku-agent-prompt-input: claude は標準入力と分けたファイルの両方を本物で試し、codex と agy はヘルプで見える範囲だけを書く（入れる・サインインするのはオーナー）。期限は 1 週間後の 2026-12-18（Sakka の案）。
- 順 8（続き）: 2026-12-11（8 時台）。とりまとめ役の依頼で、Issue #88（開発役と先行調査のモデルを、頼みの文ではなく起動の指定で、プロジェクトのフォルダの中に閉じ込める）の先行調査と、行の 1 行（詳細なし）を足した。行の詳細は先行調査の結果が出てから書く。
  - worker-confine-project（P1）: 使う人は solo-dev（修正ループと先行調査をデーモンに任せ、回したモデルがプロジェクトの外の設定や資格情報を見ないと信じて席を外す場面）。オーナーの言葉（本人の言葉。とりまとめ役が取り次いだ。2026-12-10）「道具の指定でふさぎたい。『作業フォルダの外を読めない指定』を先行調査のモデルと開発役にも付けられるか、何が動かなくなるかを調べて案を」。P1 は、外を見たことが 2 回あり、デーモンに任せる前提に関わるため（Sakka の案）。リスクフラグは third-party-app だけが当たる（Claude Code のサンドボックスと読める場所の指定に頼る）。
  - 先行調査 agent-confine-project: 合格条件は 7 つ（ファイルの道具の層、シェルの層、ビルド、git、ネットワーク、起こせること、一時のフォルダ）。期限は 2026-12-18。Linux は試していないと書く。codex・agy は #92 と同じ扱い（ヘルプで見える範囲だけ。本物の起動はオーナーが言ったときだけ）。ユーザーの CLAUDE.md が読み込まれないかは investigator-user-memory に任せた（ホームを差し替えるとサインインできないため）。
  - 代理の答え（とりまとめ役が、Sakka のお勧めのとおりに仮に決めた。オーナーは端末の前にいない。仮決め）: Q1（ネットワークが要る行をどこまで試すか）は、許す一覧を空のままにして、何がどんな出力で落ちるかだけを記録する。許す一覧が効くかは文書の記述として書くにとどめる（外に出ない決まりに沿う）。Q2（ファイルの層は効いたが、シェルのサンドボックスが効かない・ビルドが通らなくなったときの結果）は、条件つき可にし、条件として「files だけ閉じられる、シェルは開いたまま」と、動かなくなったことを書く。どちらも先行調査の試し方と結果の付け方に入れた。
- 順 8（小さな 3 本と #75・#74）: 2026-12-11（9 時台）。とりまとめ役の依頼。オーナーの言葉（本人の言葉。とりまとめ役が取り次いだ）は、12/8 昼の順「#73 → #72 → (6) #68 → (7) 詰まりの知らせ と #74 → (8) 小さな 3 本 と #75 → (9) #71・#63・#61」、12/8 の #75 について「道具を比べられないときは、道具がソースと違うときと同じ扱いにする。判定の最後の行は『merge しない』（作り直してから、判定を出し直す）」、12/8 夕の #74 について「『id が動くこと自体を直す』は順の 8 と一緒」。小さな 3 本は、12/7 の 24 個の質問の 11・24・20 番の答え（「はい」。上の「v0.2.0 の前に」）から書いた。質問の元の文は台本に残っていないので、行の 1 行と、gekidan-status・daemon-auto-merge のメモの「聞きたかったこと」から読んだ。
  - 作る順は一覧の並びのとおり（status-spike-decisions → brief-changed-ids → view-daemon-card-words → fix-tool-unknown-blocks → stuck-id-steady）。直すリポジトリは順に Daihon と入口の gekidan、Sakka、Daihon、Kantoku、Kantoku。5 本とも、待つ行（after）は通っている行だけにした。view-daemon-card-words の after を daemon-auto-merge（いま「作業中」）から fix-stop-owner-return・view-choices-undo（どちらも通っている）に替えた。
  - #74 の残り（知らせの id を動かない形にする、抑えた 1 行を修正ループの見張り直しにも出す）は、ほかの 4 本と直す所が重ならないので、1 本の行 stuck-id-steady にまとめた（Sakka の判断）。
  - fix-tool-unknown-blocks で期待が成り立たなくなる前からあるチェック 3 つ（fix-tool-fresh の s2-c2、gekidan-outside-source の s1-c1、gekidan-build-info の s2-c2）を、比べられない道具があれば「merge しない」を見る形に直した（直す前の道具では落ち、直したあとで通る）。3 つは検証待ちに戻る。この行を入れたあと、強いモデルを使える見張りで確かめ直すのがよい。
  - デーモンが dev に入れる条件には、もう「比べられない」の線がある（`auto_merge.rs` の締めの一覧。daemon-auto-merge の r1）。変わるのは、判定が「merge しない」になるので、作り直し（daemon-fix-rebuild）を比べられないときにも広げること（fix-tool-unknown-blocks の r5）。
  - 仮決め（オーナーの追認待ち）:
    - status-spike-decisions: 条件つき可の先行調査を、様子を見るの「人の確認」から「判断」に移す（2 回並べない）。
    - status-spike-decisions: 「決められず」で箱だけが残ったものは、判断に足さない（結果の記録が無く、期限切れになれば並ぶ。Issue #94 の 2 つめの案のほうで扱う）。
    - status-spike-decisions: どれを判断にするかの決まりを Daihon の `daihon status --json` に足し（キー `decision`）、入口はそれを読むだけにする（ページと同じ決まりを 1 か所に置くため）。
    - brief-changed-ids: キーの名前 `changed_ids` と 4 つの並び（`added`・`changed`・`declined`・`removed`）。見送りから戻した行は `changed` に入れる。ペルソナと先行調査は入れない。
    - view-daemon-card-words: 見出しを「デーモンの判断待ち：」にし、選んだらデーモンが次に見るときに反映すると書き、「Sakka と相談する」のボタンを外す。
    - view-daemon-card-words: 「修正ループの順番待ちに戻す」が順番待ちに入れないことと、2 本とも dev に入れるとぶつかること（Issue #89）は、この行に入れない（#89 の行で）。
    - fix-tool-unknown-blocks: 比べる口に答えない古い `daihon`・`sakka` も「比べられない」として「merge しない」になる（ふつうのプロジェクトでも）。
    - fix-tool-unknown-blocks: デーモンの作り直しを、比べられないときにも広げる。
    - stuck-id-steady: 仕分けたあとも、同じ落ち続けのあいだは知らせを足さない（stuck-once-until-triaged の「多くて 1 つ」の 0 の側）。
  - 前からあるテストのコードで、変える動きそのものを見ているものは、Sakka が読んだ範囲では見当たらなかった。近いものは fix-tool-unknown-blocks のメモに名前を書いた（Kantoku の `tool_lines_come_before_the_next_step_and_the_verdict`・`rebuild_only_when_a_tool_differs_and_nothing_was_rechecked`）。ほかの 4 本は、作る側が見つけたら書き換えずに止まって名前を伝える、と各詳細のメモに書いた。
  - 5 本とも v0.2.1 には入れない。別のプロジェクトの中身は書いていない。
- 順 8（文書だけの直しを聞かずに入れる）: 2026-12-11（午後）。とりまとめ役の依頼で daemon-merge-doc-edits を 1 行だけ足した（詳細なし）。オーナーの言葉は、別のプロジェクトをデーモンに回させて使っている中で出たもの。本人の言葉を、とりまとめ役が取り次いだ（代理の答えではない）。要点:
  - 自律の線（オーナー）: オーナーの手が要るのは 3 つだけ。(1) 最初にペルソナとシナリオを決める所、(2) 外に出る操作と戻せない操作（公開、main とタグ、送信、課金）、(3) 最後に実物を触って確かめる所。これ以外は聞かずに進める。
  - オーナー: 開発役が前からある文書を変えただけで出る判断待ちのカードは、(1)〜(3) に当たらないので、待たずに dev に入れる形にしたい。前からあるテストを変えた場合は案を出す（守りのチェックで機械的に見られるなら、カードは要らない）。
  - 事実（とりまとめ役）: 別のプロジェクトで 2 日使い、判断待ちは 10 枚ほど。どれも開発役が行の要件どおりに前からある文書を直したもので、オーナーはほとんどを「dev に入れる」にした。判断待ちの枝が 2 本たまるとあとのほうが入らない（Issue #89）、判断待ちが外せなくなる形もある（Issue #95）。聞かずに入れる形はこの 2 つの出番も減らすが、2 つを直すのはこの行ではない。
  - 事実（Sakka がコードを読んだ。Kantoku の `review_hints.rs`）: 締めの一覧の「開発役が変えた前からある文書とテスト」に出るのは、修正ループを始めた時点にあったファイルを変えた・消したものだけで、新しく足したファイルは出ない。台本ディレクトリと `.kantoku/` の中も出ない。
    - 文書は名前と場所で見分ける（`README` で始まる、`.md` で終わる、`docs` の下）。だから、エージェント向けの指示のファイル（`CLAUDE.md`・`AGENTS.md`）も文書に入る。
    - テストのファイル（`tests`・`test` の下、名前に `_test.`・`.test.`・`_spec.`、`test_` で始まる）は、行を足しただけでも出る（消した行は 0 で、足した行の数だけが付く）。
    - ソースの中のテストは、元のテストの行（`assert` を含む行、Rust の `#[cfg(test)]` の mod と `#[test]` の関数の中の行。見当）を消した・変えたときだけ出る。足しただけでは出ない。
  - リスクフラグ（Sakka が条件に 1 つずつ当てた）: 今の 1 行はどれにも当たらない（デーモンが 1 台の機械で dev に入れるだけ。git の操作は `third-party-app` に数えない）。Q4 で「ページにも出す」になったら、daemon-auto-merge と同じく `multi-machine` を立て、先行調査 browser-view-access（可）を共有する。
  - after は daemon-auto-merge（まだ作業中）と daemon-merge-all-auto。どちらも、入れる条件を決める行なので、その上に乗せる。P1 は、毎日の回し方で判断待ちが一番多く出る所のため（Sakka の案）。
  - 聞きたいこと（答えが来てから詳細を書く）:
    - Q1 変え方: (1) 既定を「文書だけの直しは聞かずに入れる」にし、プロジェクトの設定で今までどおり（判断待ち）に戻せる【お勧め: 自律の線は全部のプロジェクトに当てはまる方針で、仮決めを覆しやすくするために設定で戻せる形にする】／(2) 既定は今までどおりで、プロジェクトの設定で有効にする（approve-commit と同じ形）／(3) 既定を変え、設定は作らない。
    - Q2 文書の範囲: (1) 文書は全部聞かずに入れ、プロジェクトが「変わったら必ず聞く文書」を設定で名指しできる。名指しの既定に `CLAUDE.md`・`AGENTS.md` を入れる【お勧め: 守りの決まりを書く文書は名前がほぼ決まっていて、既定で守れる。いまの見分けでは、これらも文書に入るため】／(2) 名指しの口を作り、既定は空にする／(3) `README` と `docs` の下だけを聞かずに入れ、ほかの文書は今までどおり判断待ち。
    - Q3 前からあるテスト: (1) 行を足しただけ（消した・変えた行が 0）のテストのファイルは聞かずに入れ、行を消した・変えたテスト（ソースの中のテストを含む）は今までどおり判断待ち【お勧め: 足しただけでは守りが弱まらず、数だけで機械的に分けられる。消した・変えたは守りをゆるめたかを読まないと分からない】／(2) テストは全部今までどおり判断待ち／(3) テストも全部聞かずに入れる。
    - Q4 聞かずに入れたときに残すもの: (1) デーモンの知らせに 1 行（入れた行、dev に入れた commit、文書ごとの足した・消した行の数）を出し、`kantoku daemon status` にも直近のものを出す。差分は commit から git で読む【お勧め: 手元の 2 か所で足り、ページを足さなければ 2 台をまたがない】／(2) (1) に加えて、ページの「前回見たときからの変更」にも読むだけの項目として出す（ボタンは無し）／(3) (2) に加えて、ページに「あとで読む」カードを出す。
    - Q5 締めの一覧のほかの 4 つ（今回足した・変えたチェックのうち着手前から通っていたもの、修正ループの前からあった変更、git の動き、いまのソースと違うか比べられない道具）: (1) 今までどおり判断待ち【お勧め: どれも直しや判定を信じてよいかの知らせで、文書の中身の話ではない。道具が違う・比べられないは daemon-fix-rebuild と fix-tool-unknown-blocks が作り直しで扱う】／(2) どれかも聞かずに入れる（そのときは別の行にする）。
  - 別のプロジェクトの中身（製品、行の名前、ファイルの名前）は書いていない。
  - 2026-12-11（18 時台）: Q1〜Q5 にオーナーの答えが出た（下の「順 8（オーナーの答え。12/11 の 18 時台）」）。
- 順 8（オーナーの答え。12/11 の 18 時台）: とりまとめ役の依頼。オーナーの言葉は本人の言葉を、とりまとめ役が取り次いだもの（代理の答えではない）。各詳細のメモにそのまま写した。
  - daemon-merge-doc-edits: Q1〜Q5 は全部 1（Q3 は条件を 1 つ足す）。詳細を書いた。既定が変わるので、`notes.md` を書き足す偽の開発役で判断待ちを作っていた前からあるチェック 6 つ（daemon-auto-merge の s2-c1〜s2-c5、decision-merge-baseline の s1-c1）に、写しの `.daihon.toml` の `[auto_merge]` の `doc_edits = false` を足した（期待は変えていない。直す前でも直したあとでも通る。6 つは検証待ちに戻る）。リスクフラグは前のまま当たらない（ページに出さないので 2 台をまたがない）。
  - kantoku-prompt-not-arg: オーナーが A（標準入力）を選んだ。r2 を A の形に、r3（分けたファイル）を消して r8（標準入力の詰まり）を足し、チェックを直した。前の回は、頼みの位置を見ていた前からあるテストの書き換えを許していたが（Sakka の判断だった）、とりまとめ役の前提「前からあるテストの行は、書き換えない」と守りのチェック 2 つ（example-deadline-steady の s2-c3、script-start-busy-retry の s3-c2）に合わないので、書き換えずに、起こす直前に頼みを標準入力へ移す口を足す形にした（r7。Sakka の案。聞きたいこと Q-d）。発見 `f-20261211-kantoku-agent-prompt-input-1` を仕分けた。
  - worker-confine-project: オーナーはとりまとめ役のお勧めのとおり（切り替えを入れ、既定は `off`。まず Gekidan と別のプロジェクトで付ける。一時の場所の穴は README に書く。閉じ込められないエージェントは「閉じていません」と出して動かし、設定で起こさないを選べる）。詳細を書き、順 8 の先頭に上げた（オーナー「順を上げてかまいません」。とりまとめ役はこの行を最初に作り、kantoku-prompt-not-arg を続けて作る。after では縛らない）。Gekidan で付けるのに要ること（だれが何を置くか）は詳細のメモ。仮決め H（先行調査の作り方）はオーナーが追認した。発見 `f-20261211-agent-confine-project-1` を仕分けた。
  - own-scripts-no-mac-tools: (1) まとめる → browser-view から `~/Gekidan` も外す要件とチェックを足した。(2) の数を詳細のメモに出した（この行だけなら browser-view の 29 個で 40 分〜1 時間。own-check-gekidan-target は済んでいて足す数は 0。台本全体の `~/Gekidan` も外すなら 198 個で 4 時間 20 分〜6 時間 40 分）。browser-view のチェックの文は、オーナーが (2) を決めるまで直さない。止まっている発見 2 つ（この行と portable-scripts）は、前と同じ決定で仕分けた。
  - 聞きたかったこと（各詳細のメモ。12/11 の 19 時ごろに答えが来た。下の「順 8（Q-a〜Q-g の答え。12/11 の 19 時ごろ）」）: daemon-merge-doc-edits の Q-a（印の無い止め方）・Q-b（消した文書）・Q-c（聞く文書の一覧を外せるか）、kantoku-prompt-not-arg の Q-d（前からあるテストの扱い）、worker-confine-project の Q-e（起こしたあとに閉じたことを確かめるか）・Q-f（設定の値が読めないとき）、own-scripts-no-mac-tools の Q-g（(2) の決め方）。
  - 4 本とも v0.2.1 には入れない。別のプロジェクトの中身は書いていない。
- 順 8（Q-a〜Q-g の答え。12/11 の 19 時ごろ）: とりまとめ役の依頼。オーナーの言葉は本人の言葉を、とりまとめ役が取り次いだもの（代理の答えではない）。各詳細のメモにそのまま写した。
  - daemon-merge-doc-edits: Q-a (1) → 前からあるテストの関数の中に足した行も判断待ちにする要件 r12 と確かめ 2 つを足し、それでも拾えない形を README に書く形にした（関数の見当の付け方は Sakka の案）。Q-b (1) → 文書を消した直しも聞かずに入れ、必ず聞く文書を消したときは聞く確かめを足した。Q-c (1) → 変えていない。
  - kantoku-prompt-not-arg: Q-d (1) → いまの書き方のまま。メモだけ直した。
  - worker-confine-project: Q-e (2) → 1 回めは Kantoku の `dev` に入ったので、前の要件とチェックは変えずに、試しの呼び出しの要件 r12〜r15 と確かめ 3 つを足した（試しの形はとりまとめ役が任せ、とりまとめ役の考えをもとに Sakka が決めた。おとりは閉じた範囲の中に置かないと試しにならないので、一時の場所ではなく Kantoku の状態の置き場の下にした）。Q-f (1) → いまのまま。
  - own-scripts-no-mac-tools: Q-g (1) → browser-view の 29 個だけで回す。browser-view のチェックの文は、この回でも直していない（直すと 29 個が検証待ちに戻り、次の 3 本の修正ループの見張り直しに並ぶため。とりまとめ役が回す直前に、もう一度 Sakka に頼む）。
  - 止まっている発見 1 つ（portable-scripts）は、前と同じ決定で仕分けた。新しい質問は無い。別のプロジェクトの名前と中身は書いていない。
- 直しを並べて回す（2026-12-11 の夜。書いたのは 12/12）: とりまとめ役の依頼。オーナーの言葉は本人の言葉を、とりまとめ役が取り次いだもの（代理の答えではない）。各詳細のメモにそのまま写した。
  - オーナー「枝がぶつかる件（#89）の直しと、文書だけの直しを聞かずに入れる行（daemon-merge-doc-edits）を、先に入れてください。入ったら、〔別のプロジェクト〕でも、2〜3 本を並べて回してください。」「1 日の本数の上限（16）は、足りなければ上げます。」（12/11、別のプロジェクトの、会話から開発を頼む形について）「開発の依頼を送る前の OK（gekidan ask の許可の確認）は外す。代わりに、送った文をすぐ画面に見せ、順番待ちのあいだは取り消せるようにする。開発役がプロジェクトの外に出られないこと（#88）を、この形の前提にする。」
  - 足した行は 4 本（どれも詳細つき、P1）: gekidan-cancel（入口の取り消す口）、auto-fix-branches-merge（Issue #89。状態の記録を文字で merge せずに見張り直す、ぶつかったら止めずに作り直し、判断待ちの行を待つ行は回し始めない）、daemon-parallel（デーモンが行ごとの作業場所で並べて回す）、decision-merged-by-hand（Issue #95。手で入れた判断待ちを外す、仕分けた判断待ちを `--release` で外す）。#95 は #89 の行が大きくなるので別の行にした（Sakka の判断）。
  - 作る順（とりまとめ役の案のとおり）: daemon-merge-doc-edits → auto-fix-branches-merge → daemon-parallel。decision-merged-by-hand は auto-fix-branches-merge のあとならどこでもよい（直すファイルが daemon-parallel と重なるので、同時には回さない）。gekidan-cancel は入口だけを直し、ほかの 3 本と場所が重ならないので、先頭に置いた。after は、もう入っている行とこの回の行の間だけ。
  - fix-in-parallel（12/3 の 1 行）は書き直さず、そのまま残した。デーモンの並列は daemon-parallel で受け、fix-in-parallel は、とりまとめ役が起こす修正ループと、サブモジュールのある Gekidan 自身の台本の並列（own-script-anywhere の上）として残る。12/6 の Q37（デーモンは並列にしない）は、今回のオーナーの言葉で変わった（daemon-parallel の既定は 1 のままで、設定で増やす）。
  - リスクフラグはどの行も条件に当たらない（各詳細のメモ）。足したチェックは、守りのチェック（前からあるテストを見るもの、直す前でも 1 本ずつなので通るもの）を除いて、直す前のコードで落ちる形にした（各詳細のメモに 1 つずつ書いた）。前からあるチェックの文は変えていない。
  - 聞きたかったこと（どれもお勧めのほうで詳細を書いた。12/12 の 11 時台に、オーナーが全部お勧めのままで決めた。下の「直しを並べて回す（Q-1〜Q-8 の答え。12/12 の 11 時台）」）:
    - Q-1 取り消したとき、Sakka がもう書いた行（commit）: (1) 台本に残し、順番待ち・待ち合わせ・預かりから外すだけ。様子を見るの入れられる行にも出さない【お勧め: 台本を書くのは Sakka だけで、入口は台本を読み書きしない決まりのまま。戻せる】／(2) 取り消したら Sakka を呼んで、その行を見送りに移す（理由「頼んだ人が取り消した」）／(3) Sakka の commit を戻す。
    - Q-2 質問が残っている問答（まだ順番待ちに入っていない）: (1) 取り消せる。取り消したあとに答えると断る【お勧め: 頼んだ人が「やめた」と思う時点は、答える前のことが多い】／(2) 取り消せない（答えるか、放っておく）。
    - Q-3 プロジェクトごとの「入口は順番待ちに入れない」設定: いまは機械の全部に効く `config.json` の `enqueue`（`now`・`review`）だけ。(1) 要る。プロジェクトの登録に `enqueue` を持たせ、全体の設定より先に効かせる行を足す【お勧め: とりまとめ役が別の作業場所で行を回しているプロジェクトだけを止められ、ほかのプロジェクトは今までどおりすぐ入る】／(2) 要らない（全体の `review` と `kantoku auto-fix --disable` で足りる）。(1) なら、次の回に 1 行足す。
    - Q-4 判断待ちのブランチが dev にきれいに入らなくなったとき: (1) デーモンの様子と知らせに出し、オーナーが選ぶ。`dev に入れる` を選んでも止まらずに作り直しに回る【お勧め: 判断待ちはオーナーの判断の場で、デーモンが黙って畳むとカードだけが残る】／(2) デーモンが自分で順番待ちに戻す（自律の線の「聞かずに進める」に寄せる）。
    - Q-5 ページのカードに「dev にきれいに入らない」を出すか: (1) この回は出さず、様子と知らせだけ【お勧め: 判断待ちの発見は書き換えない決まりで、カードに出すには Daihon のページの直しが要り、2 台をまたぐ確かめが増える。選んでも止まらないので害は小さい】／(2) Daihon の行を足して、カードにも出す。
    - Q-6 上限が 1（既定）のときも、行ごとの作業場所で回すか: (1) 回す【お勧め: 12/11 の、回しているあいだに人が dev に入れて、人の変更が開発役の変更に出た件を、並べなくても直せる】／(2) 2 本以上のときだけ作業場所で回し、1 本のときは今までどおり登録したフォルダで回す。
    - Q-7 使用量の上限などでデーモン全体が止まるとき、同時に回しているほかの回: (1) すぐ止め、数えずに順番待ちに残す【お勧め: 同じエージェントの上限なら、ほかの回もすぐ当たり、使用量と時間の無駄になる】／(2) 最後まで回す。
    - Q-8 仕分けてページから消えた判断待ち: (1) デーモンの様子に出し、`kantoku auto-fix --release <行>` で外す【お勧め: 仕分けは台本の扱いの記録で、直しを入れるかの答えではない】／(2) 仕分けたら、デーモンが「このシナリオを止める」を選んだものとして扱う。
  - 別のプロジェクトの名前と中身は書いていない。
- 直しを並べて回す（Q-1〜Q-8 の答え。12/12 の 11 時台）: とりまとめ役の依頼。オーナーの言葉は本人の言葉を、とりまとめ役が取り次いだもの（代理の答えではない）。
  - オーナー「全部、お勧めのままで。本数が 1 のときも、作業場所で回す形でかまいません。写しを入れ替える前に、git に入れていないファイルに頼るチェックが無いかを、見てください。」
  - Q-1・Q-2（gekidan-cancel）、Q-4・Q-5（auto-fix-branches-merge）、Q-6・Q-7（daemon-parallel）、Q-8（decision-merged-by-hand）は、お勧めのままで決まった。4 行とも、その形のまま作られて `dev` に入っている。各詳細のメモの「聞きたかったこと」を「オーナーが決めた」に直しただけで、要件とチェックは変えていない。
  - Q-3 は (1) に決まったので、行 project-no-enqueue を足し、詳細まで書いた（グループ「入口の入れ方をプロジェクトごとに（2026-12-12）」）。設定の置き場（入口の登録 `projects.json` の項目の `enqueue`）、切り替える口（`gekidan project set <名前> --enqueue now|review|default`）、すでに待っている行の扱い、中から呼ばれたときに断ることは Sakka の仮決め（詳細のメモに 1 行ずつ）。足したチェックは、どれも直す前のコードで落ちる形にした。
  - 最後の 1 文（git に入れていないファイルに頼るチェックを見る）は、とりまとめ役が道具の写しを入れ替える前に見る仕事で、台本には入れていない。
  - 新しい質問は無い。別のプロジェクトの名前と中身は書いていない。
