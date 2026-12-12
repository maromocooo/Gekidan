//! gekidan: Daihon・Kantoku・Sakka の上に載せる薄い入口。
//!
//! - `gekidan new <置き場> --name <名前>` で、新しいプロジェクト（Git のリポジトリ・台本の雛形・スキル）を作って登録する。
//! - `gekidan project add|remove|list` で、見るプロジェクトを登録する（置き場は `GEKIDAN_HOME` など）。
//! - `gekidan status [--json]` で、登録したプロジェクトをまたいで、進んでいることと自分待ちを 1 か所で見る。
//! - `gekidan ask <名前> <文> [--json]` で、やりたいことを文で頼む（Sakka が書き、質問が残らなければ順番待ちに入る）。
//! - `gekidan answer <名前> --id <質問の id> --yes|--no|--text <文>`（または答えのファイル）で、返ってきた質問に答える。
//! - `gekidan cancel <名前> --session <問答の id>|--held <預かりの id>` で、回り始める前の頼みを取り消す。
//! - `gekidan build-info [--json]` で、この実行ファイルを作ったときの commit・ソースの場所・ソースのハッシュと、
//!   いまのソース（`GEKIDAN_BUILD_SOURCE` があればその場所）と同じかを出す（kantoku・daihon・sakka と同じ形）。
//!
//! 3 つの道具の `--json` を読むだけで、台本の形式は自分で読まない。承認と人の確認を記録する口は持たない
//! （記録は `daihon approve`・`daihon check`・ページのボタンで、人が自分で行う）。

mod answer;
mod answered;
mod ask;
mod build_info;
mod cancel;
mod enqueue_wait;
mod hold;
mod ledger;
mod new;
mod registry;
mod source_hash;
mod status;
mod timeutil;

use serde_json::{json, Value};
use std::path::PathBuf;
use std::process::ExitCode;

const HELP: &str = "\
gekidan — Daihon・Kantoku・Sakka の入口。登録したプロジェクトをまたいで、進んでいることと自分待ちを 1 か所で見る

使い方:
  gekidan new <置き場> --name <名前> [--title <表示名>] [--agent claude|codex|agy] [--json]
                                             新しいプロジェクトを作って登録する（dev のブランチの Git のリポジトリ、
                                             daihon init --v2 の台本の雛形、sakka install のスキル、最初の commit）。
                                             GitHub のリポジトリは作らず、リモートも足さない
  gekidan project add <パス> --name <名前>   プロジェクトを登録する（パスは絶対パスで残る）
  gekidan project remove <名前>              登録を外す（プロジェクトのファイルには触らない）
  gekidan project list [--json]              登録の一覧（--json の各項目に enqueue。設定が無ければ null）
  gekidan project set <名前> --enqueue now|review|default
                                             プロジェクトごとに入口の入れ方を選ぶ（projects.json の enqueue に残る）。
                                             now はすぐ入れる、review は入れずに入れるコマンドを返す、default は設定を消す
  gekidan status [--json]                    進み・自分待ち（承認・人の確認・判断・質問）・頼んだ差分・
                                             順番待ちに入れられる行（入れるコマンドつき）・ページ
  gekidan ask <名前> <文>|--file <ファイル>|- [--json]
                                             やりたいことを文で頼む。Sakka が 1 行と詳細を書き、
                                             質問・承認待ちが無ければ修正ループの順番待ちに入れる
  gekidan answer <名前> --id <質問の id> --yes|--no|--text <文> [--by owner|proxy] [--session <問答の id>] [--json]
  gekidan answer <名前> <答えのファイル> [--session <問答の id>] [--json]
                                             返ってきた質問に答える（--by を省くと本人。DAIHON_AGENT があれば代理）。Sakka が続きを書き、
                                             質問・承認待ちが残らなければ、その問答のシナリオを順番待ちに入れる
  gekidan cancel <名前> --session <問答の id>|--held <預かりの id> [--json]
                                             頼んだことを、修正ループが回り始める前なら取り消す。--session は、その問答の行を
                                             順番待ち（from: queue）・待ち合わせ（wait）・質問が残った行（questions）から外し、
                                             あとで入れ直さない。--held は、まだ Sakka が書いていない預かりの頼みを外す。
                                             回し始めた行は取り消さない（not_cancelled の reason: running・not_waiting）。
                                             Sakka が書いた行と commit は台本に残す。終了コード: 0 すべて取り消した、
                                             3 取り消せなかった行がある、2 断った（名前・id が無い、使い方の誤り、GEKIDAN_INSIDE_RUN）
  gekidan build-info [--json]                この実行ファイルを作ったときの commit・ソースの場所・ソースのハッシュと、
                                             いまのソースと同じか（同じ／違う／比べられない）を出す。終了コードは 0。
                                             --json ではキーが name・version・commit・source・source_hash・
                                             source_hash_now・source_check の 1 つのオブジェクト（kantoku build-info と同じ形）。
                                             GEKIDAN_BUILD_SOURCE に場所を渡すと、そこをいまのソースとして比べる
  gekidan --version                          gekidan <版> の 1 行
  gekidan help                               この説明

登録の置き場: $GEKIDAN_HOME、無ければ $XDG_CONFIG_HOME/gekidan、無ければ ~/.config/gekidan

status は daihon・kantoku・sakka を PATH から呼び、その --json を読むだけで、どのファイルも書き換えない。
ask は sakka brief と kantoku fix --enqueue を呼ぶだけで、台本のファイルを自分では読み書きしない。
answer は sakka sessions・sakka answer と kantoku fix --enqueue を呼ぶだけ（答えのファイルは sakka answer と同じ形）。
<登録の置き場>/config.json の \"enqueue\" を \"review\" にすると、順番待ちに入れずにコマンドだけを返す。
プロジェクトごとには gekidan project set <名前> --enqueue review で選ぶ。効く順は、プロジェクトの設定、config.json、既定の now。
ask・answer の --json と status の --json には、効いている値 enqueue_mode と出どころ enqueue_source（project・config・default）が出る。
デーモンが修正ループを回しているあいだの ask・answer は、頼み・答えを <登録の置き場>/held/ に預かり、回し終わったら待つ役が書かせる。
預かっている頼みは status に出る。待つ役がいなくなった預かりは、status と ask が待つ役を起こし直す。
環境に GEKIDAN_INSIDE_RUN（修正ループや Sakka の実行の中から呼ばれた印）があるときは、new・ask・answer・cancel は何も作らず、何も呼ばずに断る。
DAIHON_AGENT（エージェントの目印）だけのとき（秘書など、外から呼ぶエージェント）は、new・ask・answer・cancel を受け付ける。
そのときの answer は、--by の指定によらず目印の値つきの代理の答え（proxy）として記録し、--by owner は断る。
代理が答えた質問（直近 7 日。<登録の置き場>/config.json の \"proxy_answer_days\" で変えられる）は、
status の「代理が答えた質問」（--json では各プロジェクトの proxy_answers）に、直すときの gekidan ask のコマンドつきで出る。
status の「順番待ちに入れられる行」（--json では各プロジェクトの enqueue_ready）は、頼んで足した・変えた行のうち、
質問が残っておらず、まだ順番待ちに無く、kantoku fix --enqueue <シナリオ> --check が would_add と答えたもの。
status は入れない。出ている kantoku fix --enqueue のコマンドを人か秘書が打って入れる。
ask・answer・預かりの待つ役が、ペルソナの承認待ちか kantoku が断ったことで入れなかった行は、入口の待つ役が覚えて待ち、
承認や依存先が済んで kantoku fix --enqueue --check が would_add と答えたら入れる（入った理由は「作る」）。
見る間隔は GEKIDAN_ENQUEUE_POLL（既定 1 分）、待つ長さは GEKIDAN_ENQUEUE_MAX_WAIT（既定 7 日）。\"enqueue\" が \"review\" のあいだは入れない。
待っている行は status の enqueue_waiting、待つ役は enqueue_waiter、入口が入れた行（直近 7 日）は auto_enqueued に出る。
質問が残って入れなかった行と、\"review\" の回の行は待たない。待つ役がいなくなった待つ行は、status と ask が待つ役を起こし直す。
入口には記録の口が無い。承認と人の確認は、status の「次」に出るコマンドやページのボタンで、人が自分で記録する。
";

const PROJECT_HELP: &str = "\
使い方:
  gekidan project add <パス> --name <名前>
  gekidan project remove <名前>
  gekidan project list [--json]
  gekidan project set <名前> --enqueue now|review|default

project set --enqueue は、入口（ask・answer・預かり・入口の待つ役）がそのプロジェクトの行を修正ループの順番待ちに入れるかを選ぶ。
  now      すぐ入れる
  review   入れない。入れなかった行と、入れるコマンド（kantoku fix --enqueue <行> --root <場所>）を not_enqueued に返す
  default  プロジェクトの設定を消して、全体の設定（<登録の置き場>/config.json の \"enqueue\"）に従う
効く順は、プロジェクトの設定、config.json、既定の now。設定は projects.json のそのプロジェクトの項目の enqueue に残る。
環境に GEKIDAN_INSIDE_RUN（修正ループや Sakka の実行の中から呼ばれた印）があるときは、何も変えずに断る。
";

const BUILD_INFO_HELP: &str = "\
使い方:
  gekidan build-info [--json]

この実行ファイルを作ったときの commit・ソースの場所・ソースのハッシュと、いまのソースと同じか（同じ／違う／比べられない）を出す。
GEKIDAN_BUILD_SOURCE に場所を渡すと、そこをいまのソースとして比べる。終了コードは 0。
";

fn main() -> ExitCode {
    let args: Vec<String> = std::env::args().skip(1).collect();
    if args.first().map(String::as_str) == Some(hold::WAIT_SUBCOMMAND) {
        return ExitCode::from(hold::wait_cmd(&args[1..]));
    }
    if args.first().map(String::as_str) == Some(enqueue_wait::WAIT_SUBCOMMAND) {
        return ExitCode::from(enqueue_wait::wait_cmd(&args[1..]));
    }
    if args.first().map(String::as_str) == Some("ask") {
        return match ask::cmd(&args[1..]) {
            Ok(code) => ExitCode::from(code),
            Err(e) => {
                eprintln!("gekidan ask: {e}");
                ExitCode::from(2)
            }
        };
    }
    if args.first().map(String::as_str) == Some("new") {
        return ExitCode::from(new::cmd(&args[1..]));
    }
    if args.first().map(String::as_str) == Some("cancel") {
        return ExitCode::from(cancel::cmd(&args[1..]));
    }
    if args.first().map(String::as_str) == Some("answer") {
        return ExitCode::from(answer::cmd(&args[1..]));
    }
    match run(&args) {
        Ok(()) => ExitCode::SUCCESS,
        Err(e) => {
            eprintln!("gekidan: {e}");
            ExitCode::from(2)
        }
    }
}

fn is_help(a: &str) -> bool {
    matches!(a, "-h" | "--help" | "help")
}

fn run(args: &[String]) -> Result<(), String> {
    let Some(cmd) = args.first() else {
        print!("{HELP}");
        return Ok(());
    };
    let rest = &args[1..];
    match cmd.as_str() {
        a if is_help(a) => {
            print!("{HELP}");
            Ok(())
        }
        "-V" | "--version" => {
            println!("gekidan {}", env!("CARGO_PKG_VERSION"));
            Ok(())
        }
        "project" => project(rest),
        "build-info" => {
            let json = only_json_flag(rest, BUILD_INFO_HELP)?;
            build_info::run(json);
            Ok(())
        }
        "status" => status_cmd(rest),
        other => Err(format!(
            "知らないサブコマンドです: {other}（gekidan --help で一覧が見られます）"
        )),
    }
}

/// `--json` だけを受け付ける。
fn only_json_flag(args: &[String], usage: &str) -> Result<bool, String> {
    let mut json = false;
    for a in args {
        match a.as_str() {
            "--json" => json = true,
            h if is_help(h) => {
                print!("{usage}");
                std::process::exit(0);
            }
            other => return Err(format!("知らない引数です: {other}")),
        }
    }
    Ok(json)
}

fn project(args: &[String]) -> Result<(), String> {
    let Some(sub) = args.first() else {
        print!("{PROJECT_HELP}");
        return Err("project のあとに add・remove・list・set のどれかを書いてください".into());
    };
    let rest = &args[1..];
    match sub.as_str() {
        h if is_help(h) => {
            print!("{PROJECT_HELP}");
            Ok(())
        }
        "add" => {
            let mut path: Option<String> = None;
            let mut name: Option<String> = None;
            let mut i = 0;
            while i < rest.len() {
                let a = rest[i].as_str();
                if a == "--name" {
                    name = Some(
                        rest.get(i + 1)
                            .cloned()
                            .ok_or("--name のあとに名前を書いてください")?,
                    );
                    i += 2;
                    continue;
                }
                if let Some(v) = a.strip_prefix("--name=") {
                    name = Some(v.to_string());
                } else if is_help(a) {
                    print!("{PROJECT_HELP}");
                    return Ok(());
                } else if a.starts_with("--") {
                    return Err(format!("知らない引数です: {a}"));
                } else if path.is_none() {
                    path = Some(a.to_string());
                } else {
                    return Err(format!("パスは 1 つだけです: {a}"));
                }
                i += 1;
            }
            let path = path.ok_or("登録するプロジェクトのパスを書いてください（gekidan project add <パス> --name <名前>）")?;
            let name = name.ok_or("--name <名前> を書いてください")?;
            let p = registry::add(&PathBuf::from(path), &name)?;
            println!("登録しました: {}  {}", p.name, p.path.display());
            Ok(())
        }
        "remove" | "rm" => {
            let name = match rest {
                [n] if is_help(n) => {
                    print!("{PROJECT_HELP}");
                    return Ok(());
                }
                [n] => n,
                _ => return Err(
                    "外すプロジェクトの名前を 1 つ書いてください（gekidan project remove <名前>）"
                        .into(),
                ),
            };
            let p = registry::remove(name)?;
            println!(
                "外しました: {}  {}（プロジェクトのファイルはそのまま）",
                p.name,
                p.path.display()
            );
            Ok(())
        }
        "list" | "ls" => {
            let json = only_json_flag(rest, PROJECT_HELP)?;
            let projects = registry::list_json()?;
            if json {
                let v = json!({ "projects": projects });
                println!(
                    "{}",
                    serde_json::to_string_pretty(&v).expect("JSON にできる")
                );
            } else if projects.is_empty() {
                println!("登録したプロジェクトはありません（gekidan project add <パス> --name <名前> で登録します）");
            } else {
                let s =
                    |p: &Value, k: &str| p.get(k).and_then(Value::as_str).unwrap_or("").to_string();
                let w = projects
                    .iter()
                    .map(|p| s(p, "name").chars().count())
                    .max()
                    .unwrap_or(0);
                for p in &projects {
                    let name = s(p, "name");
                    let pad = w - name.chars().count();
                    let enqueue = match p.get(registry::ENQUEUE_KEY).and_then(Value::as_str) {
                        Some(e) => format!("  enqueue: {e}"),
                        None => String::new(),
                    };
                    println!("{name}{}  {}{enqueue}", " ".repeat(pad), s(p, "path"));
                }
            }
            Ok(())
        }
        "set" => project_set(rest),
        other => Err(format!(
            "知らない project のサブコマンドです: {other}（add・remove・list・set）"
        )),
    }
}

/// `gekidan project set <名前> --enqueue now|review|default`。
fn project_set(args: &[String]) -> Result<(), String> {
    if args.iter().any(|a| is_help(a)) {
        print!("{PROJECT_HELP}");
        return Ok(());
    }
    // 中から呼ばれた印があれば、何も読まずに断る（目印 DAIHON_AGENT だけなら受け付ける）
    if let Some(why) = ask::mark_refusal_for(
        std::env::var(ask::INSIDE_RUN_ENV).ok().as_deref(),
        "入口の設定を変えられません",
        "変える",
        "gekidan project set",
    ) {
        return Err(why);
    }
    let usage = "（gekidan project set <名前> --enqueue now|review|default）";
    let mut name: Option<String> = None;
    let mut enqueue: Option<String> = None;
    let mut i = 0;
    while i < args.len() {
        let a = args[i].as_str();
        if a == "--enqueue" {
            enqueue = Some(args.get(i + 1).cloned().ok_or(format!(
                "--enqueue のあとに now・review・default のどれかを書いてください{usage}"
            ))?);
            i += 2;
            continue;
        }
        if let Some(v) = a.strip_prefix("--enqueue=") {
            enqueue = Some(v.to_string());
        } else if a.starts_with("--") {
            return Err(format!("知らない引数です: {a}{usage}"));
        } else if name.is_none() {
            name = Some(a.to_string());
        } else {
            return Err(format!("名前は 1 つだけです: {a}{usage}"));
        }
        i += 1;
    }
    let name = name.ok_or(format!("設定するプロジェクトの名前を書いてください{usage}"))?;
    let Some(value) = enqueue else {
        return Err(format!(
            "--enqueue now|review|default を書いてください（プロジェクト「{name}」は何も変えていません）{usage}"
        ));
    };
    let p = registry::set_enqueue(&name, &value)?;
    match value.as_str() {
        "now" => println!(
            "{}: 入口は、頼み・答え・預かりの行をすぐ順番待ちに入れます（enqueue: now。全体の設定より先に効きます）",
            p.name
        ),
        "review" => println!(
            "{}: 入口は順番待ちに入れず、入れなかった行と入れるコマンド（kantoku fix --enqueue <行> --root <場所>）を返します（enqueue: review）。戻すには: gekidan project set {} --enqueue now",
            p.name,
            status::sh_quote(&p.name)
        ),
        _ => {
            let now = registry::home_dir()
                .and_then(|h| ask::resolve_mode(&h, &p.name))
                .map(|m| format!("いまは {}（{}）", m.mode.as_str(), m.source.as_str()))
                .unwrap_or_else(|e| format!("全体の設定が読めません: {e}"));
            println!(
                "{}: プロジェクトの設定を消しました。全体の設定（config.json の enqueue、無ければ now）に従います: {now}",
                p.name
            );
        }
    }
    Ok(())
}

fn status_cmd(args: &[String]) -> Result<(), String> {
    let json = only_json_flag(args, "使い方:\n  gekidan status [--json]\n")?;
    let projects = registry::load()?;
    let home = registry::home_dir()?;
    let now = timeutil::now_unix();
    let proxy_days = answered::proxy_days(&home);
    let items: Vec<Value> = projects
        .iter()
        .map(|p| {
            let mut v = status::collect(p, &home, now);
            let held: Vec<Value> = hold::list(&home, &p.name)
                .iter()
                .map(hold::Held::status_json)
                .collect();
            // 入口の待つ役が待っている行・待つ役・直近 7 日に入れた行（待つ役の記録を読むだけ）
            let waiting: Vec<Value> = enqueue_wait::list(&home, &p.name)
                .iter()
                .map(enqueue_wait::Row::status_json)
                .collect();
            let waiter = enqueue_wait::live_waiter(&home, &p.name);
            let auto = enqueue_wait::auto_enqueued(&home, &p.name, timeutil::now_unix());
            // 直近 7 日に gekidan cancel で取り消した問答
            let cancelled = cancel::recent(&home, &p.name, now);
            if let Some(pr) = v.get_mut("progress").and_then(Value::as_object_mut) {
                pr.insert("held".into(), Value::Array(held));
                pr.insert("enqueue_waiting".into(), Value::Array(waiting));
                pr.insert("enqueue_waiter".into(), json!(waiter));
                pr.insert("auto_enqueued".into(), Value::Array(auto));
                pr.insert("cancelled".into(), Value::Array(cancelled));
            }
            // 効いている入口の入れ方と、その出どころ（読めなければ null と理由）
            if let Some(o) = v.as_object_mut() {
                match ask::resolve_mode(&home, &p.name) {
                    Ok(m) => {
                        o.insert("enqueue_mode".into(), json!(m.mode.as_str()));
                        o.insert("enqueue_source".into(), json!(m.source.as_str()));
                    }
                    Err(e) => {
                        o.insert("enqueue_mode".into(), Value::Null);
                        o.insert("enqueue_source".into(), Value::Null);
                        o.insert("enqueue_error".into(), json!(e));
                    }
                }
            }
            // 代理が答えた質問（自分待ちには入れない。オーナーがあとで読んで直せるように出す）
            let proxy = answered::proxy_answers(&home, &p.name, now, proxy_days);
            if let Some(o) = v.as_object_mut() {
                o.insert("proxy_answers".into(), Value::Array(proxy));
                o.insert("proxy_answer_days".into(), json!(proxy_days));
            }
            v
        })
        .collect();
    if json {
        let v = json!({ "projects": items });
        println!(
            "{}",
            serde_json::to_string_pretty(&v).expect("JSON にできる")
        );
    } else {
        print!("{}", status::render(&items));
    }
    // 待つ役がいない預かりがあれば、待つ役を起こし直す（status は起こすだけで、台本も預かりも書き換えない）。
    // 修正ループや Sakka の実行の中から呼ばれたところからは起こさない。
    let marked = std::env::var(ask::INSIDE_RUN_ENV).is_ok_and(|m| !m.trim().is_empty());
    if !marked {
        if let Ok(exe) = std::env::current_exe() {
            for p in projects.iter().filter(|p| p.path.is_dir()) {
                let _ = hold::ensure_waiter(&home, p, &exe);
                // 待つ行があるのに入れる待つ役がいなければ、起こし直す（status 自身は入れない）
                let _ = enqueue_wait::ensure_waiter(&home, p, &exe);
            }
        }
    }
    Ok(())
}
