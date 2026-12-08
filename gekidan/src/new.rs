//! `gekidan new <置き場> --name <名前> [--title <表示名>] [--agent claude|codex|agy] [--json]`:
//! 新しいプロジェクトを作って入口に登録する。
//!
//! 1. 置き場のフォルダを作り、`dev` のブランチで Git のリポジトリにする（`git init`）。
//! 2. `daihon init --v2 --project <名前> [--title <表示名>]` で台本の雛形を置く。
//!    続けて `.daihon.toml` に `[commit]` の表の `approvals = true` と `spikes = true` を足す
//!    （`daihon approve persona` が承認の記録 `daihon/state/approvals.json` だけを、`kantoku spike run` が
//!    先行調査の結果と試作の箱 `prototypes/<id>/` だけを、その場で commit する設定。表がもうあれば足さない）。
//! 3. `sakka install --target <エージェント>`（既定 `claude`）でスキルを入れる。
//! 4. 作ったものを最初の commit に入れる（名義はその機械の git の設定のまま。スキルのフォルダも commit に入れる）。
//!    名義が無くて commit できないときは、作ったものを残し、commit できなかったことと打つコマンドを返す。
//! 5. 入口に `<名前>` で登録する。
//!
//! GitHub のリポジトリは作らず、リモートも足さず、外には何も送らない。
//! 置き場にもうファイルがある・名前がもう登録されている・名前が id の形でない・中から呼ばれた印 `GEKIDAN_INSIDE_RUN` がある、
//! のどれかなら、何も作らずに断る。台本の形式は自分では読まない（雛形は daihon、スキルは sakka が置く）。

use crate::ask::{code_text, first_line, run_tool, INSIDE_RUN_ENV};
use crate::registry::{self, Project};
use crate::status::sh_quote;
use serde_json::{json, Value};
use std::fs;
use std::path::Path;

pub const NEW_HELP: &str = "\
使い方:
  gekidan new <置き場> --name <名前> [--title <表示名>] [--agent claude|codex|agy] [--json]

新しいプロジェクトを作って入口に登録する。置き場は必ず書く（無ければ作る。空のフォルダでもよい）。
  1. 置き場を dev のブランチで Git のリポジトリにする（git init）
  2. daihon init --v2 --project <名前>（--title があれば渡す）で台本の雛形を置き、
     .daihon.toml に [commit] approvals = true と spikes = true を足す（daihon approve persona が承認の記録を、
     kantoku spike run が先行調査の結果と試作の箱 prototypes/<id>/ を commit する）
  3. sakka install --target <エージェント>（既定 claude）で Sakka のスキルを入れる
  4. 作ったものを最初の commit に入れる（名義はその機械の git の設定のまま）
  5. 入口に <名前> で登録する
GitHub のリポジトリは作らず、リモートも足さない。終わったら gekidan ask <名前> \"<やりたいこと>\" で頼めます。
置き場にもうファイルがあるときは何も作らずに断る（そのときは gekidan project add <置き場> --name <名前> で登録だけする）。
名前は小文字・数字・- だけ（例 herd-plugin）。環境に GEKIDAN_INSIDE_RUN（修正ループや Sakka の実行の中から呼ばれた印）があるときは断る（DAIHON_AGENT だけなら受け付ける）。
";

/// 入れられるエージェント（sakka install --target の値）。
pub const AGENTS: [&str; 3] = ["claude", "codex", "agy"];

/// 呼ぶ道具の名前（テストでは偽の道具に差し替える）。
#[derive(Debug, Clone)]
pub struct NewTools {
    pub git: String,
    pub daihon: String,
    pub sakka: String,
}

impl Default for NewTools {
    fn default() -> Self {
        NewTools {
            git: "git".into(),
            daihon: "daihon".into(),
            sakka: "sakka".into(),
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct NewArgs {
    pub path: String,
    pub name: String,
    pub title: Option<String>,
    pub agent: String,
    pub json: bool,
}

/// 引数を読む（`--help` なら `None`）。
pub fn parse_args(args: &[String]) -> Result<Option<NewArgs>, String> {
    let mut path: Option<String> = None;
    let mut name: Option<String> = None;
    let mut title: Option<String> = None;
    let mut agent: Option<String> = None;
    let mut json = false;
    let mut i = 0;
    while i < args.len() {
        let a = args[i].as_str();
        let mut take = |flag: &str, slot: &mut Option<String>| -> Result<bool, String> {
            if a == flag {
                let v = args
                    .get(i + 1)
                    .cloned()
                    .ok_or_else(|| format!("{flag} のあとに値を書いてください"))?;
                *slot = Some(v);
                i += 2;
                return Ok(true);
            }
            if let Some(v) = a.strip_prefix(&format!("{flag}=")) {
                *slot = Some(v.to_string());
                i += 1;
                return Ok(true);
            }
            Ok(false)
        };
        if take("--name", &mut name)?
            || take("--title", &mut title)?
            || take("--agent", &mut agent)?
        {
            continue;
        }
        match a {
            "--json" => json = true,
            "-h" | "--help" | "help" => return Ok(None),
            f if f.starts_with('-') && f != "-" => return Err(format!("知らない引数です: {f}")),
            p if path.is_none() => path = Some(p.to_string()),
            p => return Err(format!("置き場は 1 つだけです: {p}")),
        }
        i += 1;
    }
    let path = path.filter(|p| !p.is_empty()).ok_or(
        "置き場を書いてください（gekidan new <置き場> --name <名前>。置き場は必ず指定します）",
    )?;
    let name = name.ok_or("--name <名前> を書いてください（例 --name herd-plugin）")?;
    let agent = agent.unwrap_or_else(|| "claude".into());
    if !AGENTS.contains(&agent.as_str()) {
        return Err(format!(
            "--agent は claude・codex・agy のどれかです（いまは {agent}）"
        ));
    }
    let title = title.filter(|t| !t.trim().is_empty());
    Ok(Some(NewArgs {
        path,
        name,
        title,
        agent,
        json,
    }))
}

/// 名前がプロジェクトの id の形（小文字・数字・`-`。先頭と末尾は小文字か数字、`-` は続けない）か。
pub fn check_id(name: &str) -> Result<(), String> {
    let ok = !name.is_empty()
        && name
            .chars()
            .all(|c| c.is_ascii_lowercase() || c.is_ascii_digit() || c == '-')
        && !name.starts_with('-')
        && !name.ends_with('-')
        && !name.contains("--");
    if ok {
        Ok(())
    } else {
        Err(format!(
            "名前「{name}」はプロジェクトの id の形ではありません。小文字・数字・- だけで書いてください（例 herd-plugin）。何も作っていません"
        ))
    }
}

/// スキルの置き場（sakka install が入れる場所）。
pub fn skill_dir(agent: &str) -> &'static str {
    match agent {
        "claude" => ".claude/skills/sakka",
        _ => ".agents/skills/sakka",
    }
}

/// PATH から道具を探す（`/` を含む名前はそのまま見る）。
fn find_tool(tool: &str) -> bool {
    use std::os::unix::fs::PermissionsExt;
    let is_exe = |p: &Path| {
        fs::metadata(p)
            .map(|m| m.is_file() && m.permissions().mode() & 0o111 != 0)
            .unwrap_or(false)
    };
    if tool.contains('/') {
        return is_exe(Path::new(tool));
    }
    std::env::var_os("PATH")
        .map(|paths| std::env::split_paths(&paths).any(|d| is_exe(&d.join(tool))))
        .unwrap_or(false)
}

/// Daihon の設定ファイル（daihon init が置く）。
pub const CONFIG_FILE: &str = ".daihon.toml";
/// 承認の記録をその場で commit する設定の表と行（Daihon の approve-commit が読む）。
pub const APPROVE_COMMIT_TABLE: &str = "[commit]";
pub const APPROVE_COMMIT_LINE: &str = "approvals = true";
/// 先行調査の結果と試作の箱をその場で commit する設定の行（Kantoku の spike-run-commit が読む。Issue #77）。
pub const SPIKE_COMMIT_LINE: &str = "spikes = true";

/// `daihon init` が置いた `.daihon.toml` の末尾に、`[commit]` の表と `approvals = true`・`spikes = true` を足す。
/// 設定の中身は解釈しない（`[commit]` の見出しの行がもうあれば、daihon の決めたとおりにして何も足さない）。
/// 足したら `true`、もうあって足さなかったら `false`。
pub fn enable_approve_commit(root: &Path) -> Result<bool, String> {
    let file = root.join(CONFIG_FILE);
    let text = fs::read_to_string(&file)
        .map_err(|e| format!("daihon init のあとに {} が読めません: {e}", file.display()))?;
    let has_table = text.lines().any(|l| {
        let l = l.split('#').next().unwrap_or("").trim();
        l.strip_prefix('[')
            .and_then(|r| r.strip_suffix(']'))
            .is_some_and(|name| name.trim() == "commit")
    });
    if has_table {
        return Ok(false);
    }
    let mut out = text;
    if !out.is_empty() && !out.ends_with('\n') {
        out.push('\n');
    }
    out.push_str(
        "\n# daihon approve persona のあとで、承認の記録（state/approvals.json）だけをその場で commit する（gekidan new が有効にした）\n\
         # kantoku spike run のあとで、先行調査の結果（state/spikes/<id>.json）と試作の箱（prototypes/<id>/）だけをその場で commit する（同上）\n",
    );
    out.push_str(&format!(
        "{APPROVE_COMMIT_TABLE}\n{APPROVE_COMMIT_LINE}\n{SPIKE_COMMIT_LINE}\n"
    ));
    fs::write(&file, out).map_err(|e| format!("{} に書けません: {e}", file.display()))?;
    Ok(true)
}

/// 断るとき（何も作っていない）。
#[derive(Debug)]
pub struct Refusal(pub String);

fn tail(s: &str, n: usize) -> String {
    let lines: Vec<&str> = s.lines().filter(|l| !l.trim().is_empty()).collect();
    lines[lines.len().saturating_sub(n)..].join(" / ")
}

/// 作る。断るときは何も作らずに `Err`。作り始めたあとは、うまくいかなくても `Ok`（`ok: false` と理由）を返す。
/// `register` は登録の口（テストでは差し替える）。
pub fn run(
    a: &NewArgs,
    mark: Option<&str>,
    projects: &[Project],
    tools: &NewTools,
    register: impl FnOnce(&Path, &str) -> Result<Project, String>,
) -> Result<Value, Refusal> {
    if let Some(m) = mark.map(str::trim).filter(|m| !m.is_empty()) {
        return Err(Refusal(format!(
            "修正ループや Sakka の実行の中から呼ばれた所（環境変数 {INSIDE_RUN_ENV}={m} が付いている）からは、新しいプロジェクトを作りません。\
             中から呼ばれたエージェントが、自分で次の仕事を増やせないようにするためです。\
             作るときは、人か外から呼ぶエージェントが、{INSIDE_RUN_ENV} の無い端末で gekidan new を打ってください（何も作っていません）"
        )));
    }
    check_id(&a.name).map_err(Refusal)?;
    if let Some(p) = projects.iter().find(|p| p.name == a.name) {
        return Err(Refusal(format!(
            "名前「{}」はもう登録されています（場所: {}）。別の名前にしてください。何も作っていません",
            a.name,
            p.path.display()
        )));
    }
    let path = registry::absolute(Path::new(&a.path));
    let q_path = sh_quote(&path.to_string_lossy());
    if path.exists() {
        if !path.is_dir() {
            return Err(Refusal(format!(
                "{} はフォルダではないファイルです。別の置き場を書いてください。何も作っていません",
                path.display()
            )));
        }
        let non_empty = fs::read_dir(&path)
            .map_err(|e| Refusal(format!("{} の中が読めません: {e}", path.display())))?
            .next()
            .is_some();
        if non_empty {
            return Err(Refusal(format!(
                "{} にはもうファイルがあるので、何も作りません。いまあるものをそのまま入口に登録するなら \
                 gekidan project add {q_path} --name {} を打ってください（台本がまだ無ければ、そのフォルダで daihon init --v2 を打ちます）",
                path.display(),
                a.name
            )));
        }
    }
    for t in [&tools.git, &tools.daihon, &tools.sakka] {
        if !find_tool(t) {
            return Err(Refusal(format!(
                "{t} が PATH に見つからないので、何も作りません（daihon・sakka は scripts/build-tools.sh で作れます）"
            )));
        }
    }

    // ここから作る
    let mut steps: Vec<Value> = Vec::new();
    let mut next: Vec<String> = Vec::new();
    let mut error: Option<String> = None;
    let mut commit: Option<String> = None;
    let mut commit_error: Option<String> = None;
    let mut registered = false;
    // 承認の記録を commit する設定: 足した（true）・もうあった（false）・まだ（None）
    let mut approve_commit: Option<bool> = None;
    let path_s = path.to_string_lossy().into_owned();

    let mut step = |label: &str, dir: &Path, tool: &str, args: &[&str]| -> Result<(), String> {
        let shown = format!("{tool} {}", args.join(" "));
        let r = run_tool(dir, tool, args)?;
        let ok = r.code == Some(0);
        steps.push(json!({ "step": label, "command": shown, "ok": ok }));
        if ok {
            Ok(())
        } else {
            Err(format!(
                "{shown} が終了コード {} で終わりました: {}",
                code_text(r.code),
                tail(&format!("{}\n{}", r.stdout, r.stderr), 3)
            ))
        }
    };

    let made = (|| -> Result<(), String> {
        fs::create_dir_all(&path).map_err(|e| format!("{} が作れません: {e}", path.display()))?;
        step("git", &path, &tools.git, &["init", "-q"])?;
        // 古い git でも dev になるよう、最初の commit の前に HEAD の行き先を dev にする
        step(
            "git",
            &path,
            &tools.git,
            &["symbolic-ref", "HEAD", "refs/heads/dev"],
        )?;
        let mut init = vec!["init", "--v2", "--project", a.name.as_str()];
        if let Some(t) = &a.title {
            init.push("--title");
            init.push(t.as_str());
        }
        step("daihon", &path, &tools.daihon, &init)?;
        // 承認の記録をその場で commit する設定（approve-commit）を、最初の commit の前に足す
        approve_commit = Some(enable_approve_commit(&path)?);
        step(
            "sakka",
            &path,
            &tools.sakka,
            &[
                "install",
                "--target",
                a.agent.as_str(),
                "--root",
                path_s.as_str(),
            ],
        )?;
        Ok(())
    })();
    if let Err(e) = made {
        error = Some(format!(
            "{e}。作りかけのものは {} に残っています（登録はしていません）。中を見て消すか、直してから gekidan project add {q_path} --name {} で登録してください",
            path.display(),
            a.name
        ));
    }

    if error.is_none() {
        // 最初の commit（名義はその機械の git の設定のまま。スキルのフォルダも入れる）。
        // 名義が設定に無いとき、git はユーザー名とホスト名から名義を推測してしまうので、
        // user.useConfigOnly で推測を止める（設定か GIT_AUTHOR_* などの環境にある名義だけを使う）。
        let message = format!(
            "gekidan new: {} を始める（台本の雛形と Sakka のスキル）",
            a.name
        );
        let added = run_tool(&path, &tools.git, &["add", "-A"]);
        let committed = match added {
            Ok(r) if r.code == Some(0) => run_tool(
                &path,
                &tools.git,
                &[
                    "-c",
                    "user.useConfigOnly=true",
                    "commit",
                    "-q",
                    "-m",
                    message.as_str(),
                ],
            ),
            Ok(r) => Ok(r),
            Err(e) => Err(e),
        };
        match committed {
            Ok(r) if r.code == Some(0) => {
                steps.push(
                    json!({ "step": "commit", "command": "git add -A && git commit", "ok": true }),
                );
                commit = run_tool(&path, &tools.git, &["rev-parse", "HEAD"])
                    .ok()
                    .filter(|r| r.code == Some(0))
                    .map(|r| r.stdout.trim().to_string())
                    .filter(|s| !s.is_empty());
            }
            other => {
                steps.push(
                    json!({ "step": "commit", "command": "git add -A && git commit", "ok": false }),
                );
                let why = match other {
                    Ok(r) => {
                        let text = format!("{}\n{}", r.stdout, r.stderr);
                        let ident = ["user.email", "user.name", "who you are", "ident"]
                            .iter()
                            .any(|k| text.contains(k));
                        if ident {
                            "git の名義（user.name・user.email）が無いので commit できませんでした"
                                .to_string()
                        } else {
                            format!(
                                "git commit が終了コード {} で終わり、commit できませんでした: {}",
                                code_text(r.code),
                                first_line(&tail(&text, 3))
                            )
                        }
                    }
                    Err(e) => format!("commit できませんでした: {e}"),
                };
                commit_error = Some(format!(
                    "{why}。作ったものは {} に残っています",
                    path.display()
                ));
                next.push(format!(
                    "git -C {q_path} config user.name \"<名前>\" && git -C {q_path} config user.email \"<メールアドレス>\"（この機械の全部のリポジトリに使うなら git config --global …）"
                ));
                next.push(format!(
                    "git -C {q_path} add -A && git -C {q_path} commit -m {}",
                    sh_quote(&message)
                ));
            }
        }

        // 入口に登録する（commit できなかったときも、作ったものは登録する）
        match register(&path, &a.name) {
            Ok(_) => registered = true,
            Err(e) => {
                error = Some(format!(
                    "入口に登録できませんでした: {e}。作ったものは {} に残っています。gekidan project add {q_path} --name {} で登録できます",
                    path.display(),
                    a.name
                ))
            }
        }
        next.push(format!(
            "gekidan ask {} \"<やりたいこと>\"",
            sh_quote(&a.name)
        ));
    }

    let ok = error.is_none() && commit_error.is_none();
    Ok(json!({
        "ok": ok,
        "name": a.name,
        "title": a.title,
        "path": path_s,
        "agent": a.agent,
        "skill_dir": skill_dir(&a.agent),
        "commit": commit,
        "commit_error": commit_error,
        "registered": registered,
        "approve_commit": approve_commit.map(|added| json!({ "enabled": true, "added": added })),
        "branch": "dev",
        "remote": Value::Null,
        "steps": steps,
        "next": next,
        "error": error,
    }))
}

/// 人が読む返事。
pub fn render(v: &Value) -> String {
    let s = |k: &str| v.get(k).and_then(Value::as_str).unwrap_or("");
    let mut o = String::new();
    if v.get("error").and_then(Value::as_str).is_some() {
        o.push_str(&format!(
            "新しいプロジェクト {} は作り終えられませんでした\n",
            s("name")
        ));
    } else if v.get("commit").and_then(Value::as_str).is_none() {
        o.push_str(&format!(
            "新しいプロジェクトを作りましたが、最初の commit はまだです: {}\n",
            s("name")
        ));
    } else {
        o.push_str(&format!("新しいプロジェクトを作りました: {}\n", s("name")));
    }
    o.push_str(&format!("  場所: {}\n", s("path")));
    o.push_str("  Git: dev のブランチ（リモートなし。GitHub のリポジトリは作っていません）\n");
    o.push_str(&format!("  スキル: {}（{}）\n", s("skill_dir"), s("agent")));
    if v.pointer("/approve_commit/enabled") == Some(&json!(true)) {
        o.push_str(&format!(
            "  承認の記録: daihon approve persona が daihon/state/approvals.json を commit する（{CONFIG_FILE} の {APPROVE_COMMIT_TABLE} {APPROVE_COMMIT_LINE}）\n"
        ));
        o.push_str(&format!(
            "  先行調査: kantoku spike run が結果と試作の箱 prototypes/<id>/ を commit する（{CONFIG_FILE} の {APPROVE_COMMIT_TABLE} {SPIKE_COMMIT_LINE}）\n"
        ));
    }
    match v.get("commit").and_then(Value::as_str) {
        Some(c) => o.push_str(&format!("  最初の commit: {c}\n")),
        None => o.push_str("  最初の commit: なし\n"),
    }
    if v.get("registered") == Some(&json!(true)) {
        o.push_str(&format!(
            "  登録した名前: {}（gekidan status に出ます）\n",
            s("name")
        ));
    } else {
        o.push_str("  登録: していません\n");
    }
    for k in ["commit_error", "error"] {
        if let Some(e) = v.get(k).and_then(Value::as_str) {
            o.push_str(&format!("  ! {e}\n"));
        }
    }
    let next: Vec<&str> = v
        .get("next")
        .and_then(Value::as_array)
        .into_iter()
        .flatten()
        .filter_map(Value::as_str)
        .collect();
    if !next.is_empty() {
        o.push_str("次に:\n");
        for n in next {
            o.push_str(&format!("  {n}\n"));
        }
    }
    o
}

/// コマンドの入口。終了コードを返す（0: 作って登録した、1: 作り始めたが終えられなかった、2: 断った）。
pub fn cmd(args: &[String]) -> u8 {
    // 断るのは中から呼ばれた印があるときだけ。目印 DAIHON_AGENT だけ（秘書など）は受け付ける。
    let mark = std::env::var(INSIDE_RUN_ENV).ok();
    let wants_json = args.iter().any(|a| a == "--json");
    let refuse = |why: String, name: Option<&str>| -> u8 {
        if wants_json {
            let v = json!({ "ok": false, "name": name, "registered": false, "commit": null, "next": [], "error": why });
            println!(
                "{}",
                serde_json::to_string_pretty(&v).expect("JSON にできる")
            );
        }
        eprintln!("gekidan new: {why}");
        2
    };
    // 目印があれば、引数の形によらず断る（何も読まず、何も作らない）。
    let wants_help = args.iter().any(|a| a == "-h" || a == "--help");
    if let (Some(m), false) = (
        mark.as_deref().map(str::trim).filter(|m| !m.is_empty()),
        wants_help,
    ) {
        let why = run(
            &NewArgs {
                path: String::new(),
                name: String::new(),
                title: None,
                agent: "claude".into(),
                json: wants_json,
            },
            Some(m),
            &[],
            &NewTools::default(),
            |_, _| Err("呼ばない".into()),
        )
        .err()
        .map(|r| r.0)
        .unwrap_or_default();
        return refuse(why, None);
    }
    let a = match parse_args(args) {
        Ok(Some(a)) => a,
        Ok(None) => {
            print!("{NEW_HELP}");
            return 0;
        }
        Err(e) => return refuse(e, None),
    };
    let projects = match registry::load() {
        Ok(p) => p,
        Err(e) => return refuse(e, Some(&a.name)),
    };
    match run(
        &a,
        mark.as_deref(),
        &projects,
        &NewTools::default(),
        registry::add,
    ) {
        Err(Refusal(why)) => refuse(why, Some(&a.name)),
        Ok(v) => {
            if a.json {
                println!(
                    "{}",
                    serde_json::to_string_pretty(&v).expect("JSON にできる")
                );
            } else {
                print!("{}", render(&v));
            }
            if v.get("ok") == Some(&json!(true)) {
                0
            } else {
                // commit できなかったことなどは、標準エラーにも 1 行ずつ出す
                for k in ["commit_error", "error"] {
                    if let Some(e) = v.get(k).and_then(Value::as_str) {
                        eprintln!("gekidan new: {e}");
                    }
                }
                1
            }
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::os::unix::fs::PermissionsExt;
    use std::path::PathBuf;

    fn strings(v: &[&str]) -> Vec<String> {
        v.iter().map(|s| s.to_string()).collect()
    }

    fn tmp(name: &str) -> PathBuf {
        let d = std::env::temp_dir().join(format!(
            "gekidan-new-test-{name}-{}-{}",
            std::process::id(),
            std::time::SystemTime::now()
                .duration_since(std::time::UNIX_EPOCH)
                .unwrap()
                .as_nanos()
        ));
        fs::create_dir_all(&d).unwrap();
        d
    }

    /// 呼ばれた引数を残すだけの偽の道具（git・daihon・sakka）。
    fn fake_tools(d: &Path) -> NewTools {
        let mk = |name: &str| {
            let f = d.join(name);
            fs::write(
                &f,
                format!(
                    "#!/bin/sh\necho \"$@\" >> '{}'\n{}",
                    d.join(format!("{name}.log")).display(),
                    // daihon init は台本の設定ファイルを置く（中身は本物の雛形の形）
                    if name == "daihon" {
                        "[ \"$1\" = init ] && printf '# Daihon の設定ファイル\\nscript_dir = \"daihon\"\\nscenarios_dir = \"scenarios\"\\n' > .daihon.toml\nexit 0\n"
                    } else {
                        ""
                    }
                ),
            )
            .unwrap();
            fs::set_permissions(&f, fs::Permissions::from_mode(0o755)).unwrap();
            f.to_string_lossy().into_owned()
        };
        NewTools {
            git: mk("git"),
            daihon: mk("daihon"),
            sakka: mk("sakka"),
        }
    }

    fn args(path: &Path, name: &str) -> NewArgs {
        NewArgs {
            path: path.to_string_lossy().into_owned(),
            name: name.into(),
            title: None,
            agent: "claude".into(),
            json: false,
        }
    }

    #[test]
    fn args_need_a_place_and_a_name() {
        assert!(parse_args(&strings(&["--name", "a"])).is_err());
        assert!(parse_args(&strings(&["/x"])).is_err());
        assert!(parse_args(&strings(&["/x", "--name", "a", "--agent", "vim"])).is_err());
        let a = parse_args(&strings(&[
            "/x", "--name=a", "--title", "表示", "--agent", "codex", "--json",
        ]))
        .unwrap()
        .unwrap();
        assert_eq!(a.name, "a");
        assert_eq!(a.title.as_deref(), Some("表示"));
        assert_eq!(a.agent, "codex");
        assert!(a.json);
        assert_eq!(
            parse_args(&strings(&["/x", "--name", "a"]))
                .unwrap()
                .unwrap()
                .agent,
            "claude"
        );
    }

    #[test]
    fn ids_are_lowercase_digits_and_dashes() {
        for ok in ["herd-plugin", "a", "app2", "x-1-y"] {
            assert!(check_id(ok).is_ok(), "{ok}");
        }
        for ng in ["Third_App", "", "-a", "a-", "a--b", "a b", "アプリ", "a/b"] {
            assert!(check_id(ng).is_err(), "{ng}");
        }
    }

    #[test]
    fn refusals_create_nothing_and_call_no_tool() {
        let d = tmp("refuse");
        let tools = fake_tools(&d);
        let used = d.join("used");
        fs::create_dir_all(&used).unwrap();
        fs::write(used.join("a.txt"), "").unwrap();
        let first = Project {
            name: "first".into(),
            path: d.join("first"),
        };
        let never = |_: &Path, _: &str| -> Result<Project, String> { panic!("登録しない") };

        let e = run(&args(&used, "used"), None, &[], &tools, never).unwrap_err();
        assert!(e.0.contains("gekidan project add"), "{}", e.0);
        let e = run(
            &args(&d.join("second"), "first"),
            None,
            std::slice::from_ref(&first),
            &tools,
            never,
        )
        .unwrap_err();
        assert!(e.0.contains("もう登録"), "{}", e.0);
        let e = run(
            &args(&d.join("third"), "Third_App"),
            None,
            &[],
            &tools,
            never,
        )
        .unwrap_err();
        assert!(e.0.contains("id の形"), "{}", e.0);
        let e = run(
            &args(&d.join("fourth"), "fourth"),
            Some("caller-x"),
            &[],
            &tools,
            never,
        )
        .unwrap_err();
        assert!(e.0.contains("GEKIDAN_INSIDE_RUN"), "{}", e.0);

        for gone in ["second", "third", "fourth"] {
            assert!(!d.join(gone).exists(), "{gone}");
        }
        assert_eq!(fs::read_dir(&used).unwrap().count(), 1);
        for t in ["git", "daihon", "sakka"] {
            assert!(!d.join(format!("{t}.log")).exists(), "{t} を呼んだ");
        }
        let _ = fs::remove_dir_all(&d);
    }

    #[test]
    fn makes_inits_installs_commits_and_registers() {
        let d = tmp("make");
        let tools = fake_tools(&d);
        let place = d.join("herd");
        let mut a = args(&place, "herd");
        a.title = Some("群れ".into());
        a.agent = "codex".into();
        let mut got: Option<(PathBuf, String)> = None;
        let v = run(&a, None, &[], &tools, |p, n| {
            got = Some((p.to_path_buf(), n.to_string()));
            Ok(Project {
                name: n.into(),
                path: p.into(),
            })
        })
        .unwrap();
        assert!(place.is_dir());
        assert_eq!(got, Some((place.clone(), "herd".into())));
        assert_eq!(v["registered"], json!(true));
        assert_eq!(v["skill_dir"], json!(".agents/skills/sakka"));
        let git = fs::read_to_string(d.join("git.log")).unwrap();
        assert!(git.contains("init -q"), "{git}");
        assert!(git.contains("symbolic-ref HEAD refs/heads/dev"), "{git}");
        assert!(git.contains("commit -q -m"), "{git}");
        assert!(!git.contains("remote"), "{git}");
        let daihon = fs::read_to_string(d.join("daihon.log")).unwrap();
        assert!(
            daihon.contains("init --v2 --project herd --title 群れ"),
            "{daihon}"
        );
        let sakka = fs::read_to_string(d.join("sakka.log")).unwrap();
        assert!(sakka.contains("install --target codex"), "{sakka}");
        assert!(v["next"]
            .as_array()
            .unwrap()
            .iter()
            .any(|n| n.as_str().unwrap().contains("gekidan ask herd")));
        assert!(render(&v).contains("gekidan ask herd"));
        // 承認の記録を commit する設定が、最初の commit の前に足されている
        let toml = fs::read_to_string(place.join(CONFIG_FILE)).unwrap();
        assert!(
            toml.starts_with("# Daihon の設定ファイル\nscript_dir = \"daihon\"\n"),
            "{toml}"
        );
        assert!(
            toml.ends_with("[commit]\napprovals = true\nspikes = true\n"),
            "{toml}"
        );
        assert_eq!(
            v["approve_commit"],
            json!({ "enabled": true, "added": true })
        );
        assert!(render(&v).contains("approvals = true"));
        assert!(render(&v).contains("spikes = true"));
        let _ = fs::remove_dir_all(&d);
    }

    #[test]
    fn approve_commit_is_added_once_and_keeps_an_existing_table() {
        let d = tmp("approve-commit");
        fs::write(d.join(CONFIG_FILE), "script_dir = \"daihon\"").unwrap();
        assert_eq!(enable_approve_commit(&d), Ok(true));
        assert_eq!(
            fs::read_to_string(d.join(CONFIG_FILE))
                .unwrap()
                .lines()
                .filter(|l| *l == "[commit]")
                .count(),
            1
        );
        // 2 回目は足さない
        assert_eq!(enable_approve_commit(&d), Ok(false));
        let t = fs::read_to_string(d.join(CONFIG_FILE)).unwrap();
        assert!(t.starts_with("script_dir = \"daihon\"\n"), "{t}");
        assert_eq!(t.lines().filter(|l| *l == "[commit]").count(), 1, "{t}");
        // daihon が [commit] を置いていれば、その決めたとおりにする
        fs::write(
            d.join(CONFIG_FILE),
            "[ commit ] # 承認\napprovals = false\n",
        )
        .unwrap();
        assert_eq!(enable_approve_commit(&d), Ok(false));
        assert_eq!(
            fs::read_to_string(d.join(CONFIG_FILE)).unwrap(),
            "[ commit ] # 承認\napprovals = false\n"
        );
        // 設定ファイルが無ければ失敗（作りかけとして報告する）
        fs::remove_file(d.join(CONFIG_FILE)).unwrap();
        assert!(enable_approve_commit(&d).is_err());
        let _ = fs::remove_dir_all(&d);
    }

    #[test]
    fn a_failed_commit_keeps_what_was_made_and_says_what_to_type() {
        let d = tmp("nocommit");
        let mut tools = fake_tools(&d);
        let git = d.join("git2");
        fs::write(
            &git,
            "#!/bin/sh\nif [ \"$3\" = commit ]; then echo 'Please tell me who you are. git config --global user.email' >&2; exit 128; fi\n",
        )
        .unwrap();
        fs::set_permissions(&git, fs::Permissions::from_mode(0o755)).unwrap();
        tools.git = git.to_string_lossy().into_owned();
        let place = d.join("noname");
        let v = run(&args(&place, "noname"), None, &[], &tools, |p, n| {
            Ok(Project {
                name: n.into(),
                path: p.into(),
            })
        })
        .unwrap();
        assert_eq!(v["ok"], json!(false));
        assert_eq!(v["commit"], Value::Null);
        assert!(place.is_dir());
        let text = render(&v);
        assert!(
            text.contains("commit") && text.contains("git config"),
            "{text}"
        );
        let _ = fs::remove_dir_all(&d);
    }
}
