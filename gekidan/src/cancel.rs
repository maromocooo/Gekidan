//! `gekidan cancel <プロジェクトの名前> --session <問答の id>|--held <預かりの id> [--json]`:
//! 入口に頼んだことを、修正ループが回り始める前なら取り消す。
//!
//! - `--session` では、その問答で入口が足した・変えた行（入口の控え `sessions/` にある行）を 1 つずつ見て、
//!   回し始めていない行を取り消す。修正ループの順番待ちにある行は `kantoku fix --dequeue` で外し（`from: queue`）、
//!   入口の待つ役が待っている行は待ち合わせから外し（`from: wait`）、質問が残っていてまだどこにも入っていない行は
//!   そのまま取り消す（`from: questions`）。取り消した問答は `<登録の置き場>/cancelled/<名前>/<問答の id>.json` に
//!   印が残り、待つ役はその問答の行を入れず、`gekidan status` の `enqueue_ready` にも出ず、`gekidan answer` は断る。
//! - いまデーモンが回している行（`.kantoku/auto-fix-running.json` の `scenario` か `runs`）は `running`、
//!   順番待ちにも待ち合わせにも無く、質問も残っていない行は `not_waiting` で、取り消さずに返す。
//! - `--held` では、まだ Sakka が書いていない預かりの頼みを外す（預かりの待つ役は、それを Sakka に渡さない）。
//! - 台本のファイルは読み書きせず、commit も戻さない（Sakka が書いた行は台本に残る）。回している修正ループは止めない。
//! - 中から呼ばれた印 `GEKIDAN_INSIDE_RUN` があるときは、何も取り消さずに断る（目印 `DAIHON_AGENT` だけなら受け付ける）。
//!
//! 終了コード: 0 取り消せなかった行が無い、3 取り消せなかった行がある（取り消せる行は取り消す）、
//! 2 断った（登録していない名前・控えに無い問答の id・無い預かりの id・口の使い方の誤り・中から呼ばれた印）、
//! 1 道具が読めないなどで途中までしかできなかった。

use crate::ask::{self, Tools, INSIDE_RUN_ENV};
use crate::enqueue_wait;
use crate::hold;
use crate::ledger;
use crate::registry::{self, Project};
use crate::timeutil;
use serde_json::{json, Value};
use std::fs;
use std::path::{Path, PathBuf};

/// 取り消した問答の印の置き場（登録の置き場の中）。
pub const CANCELLED_DIR: &str = "cancelled";
/// 取り消した問答を status に出す範囲（日）。
pub const CANCELLED_DAYS: i64 = 7;

pub const CANCEL_HELP: &str = "\
使い方:
  gekidan cancel <プロジェクトの名前> --session <問答の id> [--json]
  gekidan cancel <プロジェクトの名前> --held <預かりの id> [--json]

入口に頼んだことを、修正ループが回り始める前なら取り消す。--session と --held のどちらか 1 つだけを付ける。
問答の id は gekidan ask・gekidan answer の --json の session、預かりの id は held.id。
--session: その問答で入口が足した・変えた行のうち、順番待ちの行は順番待ちから外し（from: queue）、
  入口の待つ役が待っている行は待ち合わせから外し（from: wait）、質問が残っている行はそのまま取り消す（from: questions）。
  取り消した問答は、待つ役も入れず、gekidan status の順番待ちに入れられる行にも出ず、gekidan answer は断る。
  いまデーモンが回している行は running、もうどこにも待っていない行は not_waiting で、取り消さずに返す。
--held: まだ Sakka が書いていない預かりの頼みを外す（待つ役は Sakka に渡さない）。
Sakka が書いた行と commit は台本に残す。回している修正ループは止めない。
終了コード: 0 取り消せなかった行が無い、3 取り消せなかった行がある、
2 断った（登録していない名前・入口の控えに無い問答の id・無い預かりの id・--session と --held の両方かどちらも無い）。
--json のキー: ok・project・session・held・cancelled（scenario・from）・not_cancelled（scenario・reason）・error。
環境に GEKIDAN_INSIDE_RUN（修正ループや Sakka の実行の中から呼ばれた印）があるときは断る。
DAIHON_AGENT（エージェントの目印）だけのときは受け付ける。
";

/// 何を取り消すか。
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum Target {
    Session(String),
    Held(String),
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct CancelArgs {
    pub project: String,
    pub target: Target,
    pub json: bool,
}

/// 引数を読む。`Ok(None)` は使い方の表示。
pub fn parse_args(args: &[String]) -> Result<Option<CancelArgs>, String> {
    let mut json = false;
    let mut session: Option<String> = None;
    let mut held: Option<String> = None;
    let mut pos: Vec<String> = Vec::new();
    let mut i = 0;
    while i < args.len() {
        let a = args[i].as_str();
        match a {
            "--json" => json = true,
            "-h" | "--help" => return Ok(None),
            "--session" | "--held" => {
                let v = args
                    .get(i + 1)
                    .cloned()
                    .ok_or_else(|| format!("{a} のあとに id を書いてください"))?;
                if a == "--session" {
                    session = Some(v);
                } else {
                    held = Some(v);
                }
                i += 1;
            }
            _ if a.starts_with("--session=") => session = Some(a["--session=".len()..].to_string()),
            _ if a.starts_with("--held=") => held = Some(a["--held=".len()..].to_string()),
            _ if a.starts_with("--") => return Err(format!("知らない引数です: {a}")),
            _ => pos.push(a.to_string()),
        }
        i += 1;
    }
    let project = match pos.as_slice() {
        [p] => p.clone(),
        [] => {
            return Err("取り消すプロジェクトの名前を書いてください（gekidan cancel <プロジェクトの名前> --session <問答の id>）".into())
        }
        _ => return Err(format!("プロジェクトの名前は 1 つだけです: {}", pos.join(" "))),
    };
    let target = match (session, held) {
        (Some(s), None) => Target::Session(s),
        (None, Some(h)) => Target::Held(h),
        (Some(_), Some(_)) => {
            return Err("--session と --held は、どちらか 1 つだけを付けてください".into())
        }
        (None, None) => {
            return Err(
                "--session <問答の id> か --held <預かりの id> のどちらかを付けてください".into(),
            )
        }
    };
    Ok(Some(CancelArgs {
        project,
        target,
        json,
    }))
}

fn safe_id(id: &str) -> bool {
    !id.is_empty()
        && !id.starts_with('.')
        && id
            .chars()
            .all(|c| c.is_ascii_alphanumeric() || matches!(c, '-' | '_' | '.'))
}

fn mark_file(home: &Path, project: &str, session: &str) -> Option<PathBuf> {
    safe_id(session).then(|| {
        home.join(CANCELLED_DIR)
            .join(hold::dir_name(project))
            .join(format!("{session}.json"))
    })
}

/// その問答を取り消したか。
pub fn is_cancelled(home: &Path, project: &str, session: &str) -> bool {
    mark_file(home, project, session).is_some_and(|f| f.is_file())
}

/// 取り消した問答の印を残す（前の印があれば、シナリオを足す）。
fn write_mark(
    home: &Path,
    project: &str,
    session: &str,
    scenarios: &[String],
) -> Result<(), String> {
    let f = mark_file(home, project, session)
        .ok_or_else(|| format!("問答の id「{session}」は印にできません"))?;
    let mut all: Vec<String> = fs::read_to_string(&f)
        .ok()
        .and_then(|t| serde_json::from_str::<Value>(&t).ok())
        .and_then(|v| v.get("scenarios").and_then(Value::as_array).cloned())
        .unwrap_or_default()
        .iter()
        .filter_map(Value::as_str)
        .map(str::to_string)
        .collect();
    for s in scenarios {
        if !all.contains(s) {
            all.push(s.clone());
        }
    }
    hold::write_json_atomic(
        &f,
        &json!({
            "session": session,
            "project": project,
            "scenarios": all,
            "at": timeutil::rfc3339_utc(timeutil::now_unix()),
        }),
    )
}

/// 直近 7 日に取り消した問答（`session`・`scenarios`・`at`。新しい順）。
pub fn recent(home: &Path, project: &str, now: i64) -> Vec<Value> {
    let dir = home.join(CANCELLED_DIR).join(hold::dir_name(project));
    let Ok(rd) = fs::read_dir(&dir) else {
        return Vec::new();
    };
    let since = now - CANCELLED_DAYS * 24 * 3600;
    let mut out: Vec<Value> = rd
        .filter_map(Result::ok)
        .map(|e| e.path())
        .filter(|p| {
            let n = p
                .file_name()
                .map(|n| n.to_string_lossy().into_owned())
                .unwrap_or_default();
            !n.starts_with('.') && n.ends_with(".json")
        })
        .filter_map(|f| serde_json::from_str::<Value>(&fs::read_to_string(f).ok()?).ok())
        .filter(|v| {
            v.get("at")
                .and_then(Value::as_str)
                .and_then(timeutil::parse_rfc3339)
                .is_some_and(|t| t >= since)
        })
        .map(|v| {
            json!({
                "session": v.get("session").cloned().unwrap_or(Value::Null),
                "scenarios": v.get("scenarios").cloned().unwrap_or(json!([])),
                "at": v.get("at").cloned().unwrap_or(Value::Null),
            })
        })
        .collect();
    out.sort_by(|a, b| {
        let at = |v: &Value| {
            v.get("at")
                .and_then(Value::as_str)
                .unwrap_or("")
                .to_string()
        };
        at(b).cmp(&at(a))
    });
    out
}

/// いまデーモンが回しているシナリオ（印があり、プロセスが動いているもの）。
pub fn running_scenarios(root: &Path) -> Vec<String> {
    let Ok(text) = fs::read_to_string(root.join(hold::RUNNING_FILE)) else {
        return Vec::new();
    };
    let Ok(v) = serde_json::from_str::<Value>(&text) else {
        return Vec::new();
    };
    let alive = |o: &Value| match o.get("pid").and_then(Value::as_u64) {
        Some(pid) => u32::try_from(pid).is_ok_and(hold::pid_alive),
        None => true,
    };
    let mut out: Vec<String> = Vec::new();
    let top_has_pid = v.get("pid").is_some();
    if top_has_pid && !alive(&v) {
        return out;
    }
    if top_has_pid {
        if let Some(s) = v
            .get("scenario")
            .and_then(Value::as_str)
            .filter(|s| !s.is_empty())
        {
            out.push(s.to_string());
        }
    }
    for r in v
        .get("runs")
        .and_then(Value::as_array)
        .into_iter()
        .flatten()
    {
        let s = match r {
            Value::String(s) => Some(s.as_str()),
            Value::Object(_) if alive(r) => r.get("scenario").and_then(Value::as_str),
            _ => None,
        };
        if let Some(s) = s.filter(|s| !s.is_empty()) {
            if !out.iter().any(|x| x == s) {
                out.push(s.to_string());
            }
        }
    }
    out
}

/// 断るとき（何も取り消さない）。
#[derive(Debug)]
pub struct Refusal(pub String);

fn find_project<'a>(projects: &'a [Project], name: &str) -> Result<&'a Project, Refusal> {
    let p = projects.iter().find(|p| p.name == name).ok_or_else(|| {
        Refusal(format!(
            "プロジェクト「{name}」は登録されていません（gekidan project list で一覧、gekidan project add <パス> --name {name} で登録）"
        ))
    })?;
    if !p.path.is_dir() {
        return Err(Refusal(format!(
            "プロジェクト「{}」の場所 {} がフォルダとして見つかりません",
            p.name,
            p.path.display()
        )));
    }
    Ok(p)
}

fn base(project: &str) -> serde_json::Map<String, Value> {
    let mut o = serde_json::Map::new();
    o.insert("ok".into(), json!(true));
    o.insert("project".into(), json!(project));
    o.insert("session".into(), Value::Null);
    o.insert("held".into(), Value::Null);
    o.insert("cancelled".into(), json!([]));
    o.insert("not_cancelled".into(), json!([]));
    o.insert("error".into(), Value::Null);
    o
}

/// 取り消しを回す。断るときは `Err`（何も取り消さない）。
pub fn run(
    a: &CancelArgs,
    home: &Path,
    projects: &[Project],
    tools: &Tools,
) -> Result<Value, Refusal> {
    let p = find_project(projects, &a.project)?;
    match &a.target {
        Target::Held(id) => cancel_held(home, p, id),
        Target::Session(s) => cancel_session(home, p, s, tools),
    }
}

fn cancel_held(home: &Path, p: &Project, id: &str) -> Result<Value, Refusal> {
    let Some(h) = hold::list(home, &p.name).into_iter().find(|h| h.id == id) else {
        return Err(Refusal(format!(
            "預かり「{id}」はプロジェクト「{}」にありません（もう Sakka が書いたか、取り消したか、id が違います。gekidan status で預かりの一覧が見られます）",
            p.name
        )));
    };
    hold::remove(&h).map_err(Refusal)?;
    let mut o = base(&p.name);
    o.insert("held".into(), json!({ "id": h.id, "cancelled": true }));
    Ok(Value::Object(o))
}

fn cancel_session(
    home: &Path,
    p: &Project,
    session: &str,
    tools: &Tools,
) -> Result<Value, Refusal> {
    if !ledger::exists(home, &p.name, session) {
        return Err(Refusal(format!(
            "問答「{session}」は、プロジェクト「{}」の入口の控えにありません（gekidan ask・gekidan answer の --json の session を指してください）",
            p.name
        )));
    }
    let scenarios = ask::scenario_ids(&ledger::load(home, &p.name, session));
    let root = p.path.to_string_lossy().into_owned();
    let mut errors: Vec<String> = Vec::new();

    // いまの様子を読む（読むだけ）
    let running = running_scenarios(&p.path);
    let queue = enqueue_wait::queued(p, tools);
    if queue.is_none() {
        errors
            .push("kantoku fix --queue --json が読めないので、順番待ちの行は外していません".into());
    }
    let queue = queue.unwrap_or_default();
    let open = enqueue_wait::open_sessions(p, tools);
    let has_questions = open
        .as_ref()
        .is_some_and(|o| o.iter().any(|s| s == session));
    let waiting: Vec<enqueue_wait::Row> = enqueue_wait::list(home, &p.name)
        .into_iter()
        .filter(|r| r.session == session)
        .collect();

    // 1. 行ごとに、どこから外すかを決める
    let mut plan: Vec<(String, &'static str)> = Vec::new();
    let mut not_cancelled: Vec<Value> = Vec::new();
    for id in &scenarios {
        if running.contains(id) {
            not_cancelled.push(json!({ "scenario": id, "reason": "running" }));
        } else if queue.contains(id) {
            plan.push((id.clone(), "queue"));
        } else if waiting.iter().any(|r| &r.scenario == id) {
            plan.push((id.clone(), "wait"));
        } else if has_questions {
            plan.push((id.clone(), "questions"));
        } else {
            not_cancelled.push(json!({ "scenario": id, "reason": "not_waiting" }));
        }
    }

    // 2. 先に印を残す（待つ役が、外しているあいだに入れ直さないように）
    if !plan.is_empty() || (scenarios.is_empty() && has_questions) {
        let ids: Vec<String> = plan.iter().map(|(id, _)| id.clone()).collect();
        write_mark(home, &p.name, session, &ids).map_err(Refusal)?;
    }

    // 3. 外す
    let mut cancelled: Vec<Value> = Vec::new();
    for (id, from) in plan {
        // 待ち合わせの行は、どこから外したかによらず消す（その問答の行は、もう入れない）
        for r in waiting.iter().filter(|r| r.scenario == id) {
            enqueue_wait::cancel_row(home, &p.name, r);
        }
        if from == "queue" {
            match ask::run_tool(
                &p.path,
                &tools.kantoku,
                &["fix", "--dequeue", &id, "--root", &root, "--json"],
            ) {
                Err(e) => {
                    errors.push(format!("{id}: {e}"));
                    continue;
                }
                Ok(r) => {
                    let outcome = serde_json::from_str::<Value>(r.stdout.trim())
                        .ok()
                        .and_then(|v| v.get("outcome").and_then(Value::as_str).map(str::to_string))
                        .unwrap_or_default();
                    match outcome.as_str() {
                        "removed" => {}
                        // あいだに外れていた: 待ち合わせか質問で取り消したことにする
                        "not_queued" => {
                            let from = if waiting.iter().any(|r| r.scenario == id) {
                                "wait"
                            } else if has_questions {
                                "questions"
                            } else {
                                not_cancelled
                                    .push(json!({ "scenario": id, "reason": "not_waiting" }));
                                continue;
                            };
                            cancelled.push(json!({ "scenario": id, "from": from }));
                            continue;
                        }
                        _ => {
                            errors.push(format!(
                                "{id}: kantoku fix --dequeue が外しませんでした（終了コード {}）: {}",
                                ask::code_text(r.code),
                                ask::first_line(if r.stdout.trim().is_empty() {
                                    &r.stderr
                                } else {
                                    &r.stdout
                                })
                            ));
                            continue;
                        }
                    }
                }
            }
        }
        cancelled.push(json!({ "scenario": id, "from": from }));
    }

    let mut o = base(&p.name);
    o.insert("session".into(), json!(session));
    o.insert("cancelled".into(), Value::Array(cancelled));
    o.insert("not_cancelled".into(), Value::Array(not_cancelled));
    if !errors.is_empty() {
        o.insert("ok".into(), json!(false));
        o.insert("error".into(), json!(errors.join("; ")));
    }
    Ok(Value::Object(o))
}

fn from_ja(from: &str) -> &str {
    match from {
        "queue" => "修正ループの順番待ちから外した",
        "wait" => "入口の待つ役の待ち合わせから外した",
        "questions" => "質問が残っていて、まだどこにも入っていなかった",
        other => other,
    }
}

fn reason_ja(reason: &str) -> &str {
    match reason {
        "running" => "いまデーモンが修正ループを回している（回し始めた行は取り消さない）",
        "not_waiting" => {
            "順番待ちにも待ち合わせにも無く、質問も残っていない（回し終えたか、外された）"
        }
        other => other,
    }
}

/// 人が読む形。
pub fn render(v: &Value) -> String {
    let s = |k: &str| v.get(k).and_then(Value::as_str).unwrap_or("").to_string();
    let mut o = String::new();
    if let Some(h) = v.get("held").filter(|h| h.is_object()) {
        o.push_str(&format!(
            "取り消した: 預かり {}（{} — Sakka には渡しません）\n",
            h.get("id").and_then(Value::as_str).unwrap_or(""),
            s("project")
        ));
    } else {
        o.push_str(&format!("問答 {}（{}）\n", s("session"), s("project")));
        let c = v
            .get("cancelled")
            .and_then(Value::as_array)
            .cloned()
            .unwrap_or_default();
        let n = v
            .get("not_cancelled")
            .and_then(Value::as_array)
            .cloned()
            .unwrap_or_default();
        if c.is_empty() && n.is_empty() {
            o.push_str("  入口が足した・変えた行はありません\n");
        }
        for it in &c {
            let f = it.get("from").and_then(Value::as_str).unwrap_or("");
            o.push_str(&format!(
                "  取り消した: {}（{f}: {}）\n",
                it.get("scenario").and_then(Value::as_str).unwrap_or(""),
                from_ja(f)
            ));
        }
        for it in &n {
            let r = it.get("reason").and_then(Value::as_str).unwrap_or("");
            o.push_str(&format!(
                "  取り消せなかった: {}（{r}: {}）\n",
                it.get("scenario").and_then(Value::as_str).unwrap_or(""),
                reason_ja(r)
            ));
        }
        o.push_str("  Sakka が書いた行と commit は台本に残しています（消すときは gekidan ask で頼みます）\n");
    }
    if let Some(e) = v.get("error").and_then(Value::as_str) {
        o.push_str(&format!("  できなかったこと: {e}\n"));
    }
    o
}

fn print_json(v: &Value) {
    println!(
        "{}",
        serde_json::to_string_pretty(v).expect("JSON にできる")
    );
}

/// コマンドの入口。終了コードを返す。
pub fn cmd(args: &[String]) -> u8 {
    let wants_help = args.iter().any(|a| a == "-h" || a == "--help");
    let wants_json = args.iter().any(|a| a == "--json");
    let project_arg = args.iter().find(|a| !a.starts_with("--")).cloned();
    let refuse = |project: Option<&str>, why: &str| -> u8 {
        if wants_json {
            let mut o = base(project.unwrap_or(""));
            o.insert("ok".into(), json!(false));
            o.insert("project".into(), json!(project));
            o.insert("error".into(), json!(why));
            print_json(&Value::Object(o));
        }
        eprintln!("gekidan cancel: {why}");
        2
    };
    // 中から呼ばれた印があれば、引数の形によらず断る（何も読まず、どの道具も呼ばない）
    if !wants_help {
        let inside = std::env::var(INSIDE_RUN_ENV).ok();
        if let Some(why) = ask::mark_refusal_for(
            inside.as_deref(),
            "取り消せません",
            "取り消す",
            "gekidan cancel",
        ) {
            return refuse(project_arg.as_deref(), &why);
        }
    }
    let a = match parse_args(args) {
        Ok(Some(a)) => a,
        Ok(None) => {
            print!("{CANCEL_HELP}");
            return 0;
        }
        Err(e) => return refuse(project_arg.as_deref(), &e),
    };
    let result = match registry::home_dir().and_then(|h| Ok((registry::load()?, h))) {
        Err(e) => Err(Refusal(e)),
        Ok((projects, home)) => run(&a, &home, &projects, &Tools::default()),
    };
    match result {
        Err(Refusal(why)) => refuse(Some(&a.project), &why),
        Ok(v) => {
            if a.json {
                print_json(&v);
            } else {
                print!("{}", render(&v));
            }
            if v.get("ok") != Some(&json!(true)) {
                1
            } else if v
                .get("not_cancelled")
                .and_then(Value::as_array)
                .is_some_and(|n| !n.is_empty())
            {
                3
            } else {
                0
            }
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn strings(v: &[&str]) -> Vec<String> {
        v.iter().map(|s| s.to_string()).collect()
    }

    fn tmp(name: &str) -> PathBuf {
        let d = std::env::temp_dir().join(format!(
            "gekidan-cancel-test-{name}-{}-{}",
            std::process::id(),
            std::time::SystemTime::now()
                .duration_since(std::time::UNIX_EPOCH)
                .unwrap()
                .as_nanos()
        ));
        fs::create_dir_all(&d).unwrap();
        d
    }

    #[test]
    fn args_take_exactly_one_of_session_or_held() {
        let a = parse_args(&strings(&["app", "--session", "s-1", "--json"]))
            .unwrap()
            .unwrap();
        assert_eq!(a.target, Target::Session("s-1".into()));
        assert!(a.json);
        let a = parse_args(&strings(&["app", "--held=h-1"]))
            .unwrap()
            .unwrap();
        assert_eq!(a.target, Target::Held("h-1".into()));
        assert!(parse_args(&strings(&["app", "--session", "s", "--held", "h"])).is_err());
        assert!(parse_args(&strings(&["app"])).is_err());
        assert!(parse_args(&strings(&["--session", "s"])).is_err());
        assert!(parse_args(&strings(&["app", "--help"])).unwrap().is_none());
    }

    #[test]
    fn marks_are_kept_and_listed_for_seven_days() {
        let home = tmp("mark");
        assert!(!is_cancelled(&home, "app", "s-1"));
        write_mark(&home, "app", "s-1", &["a".into()]).unwrap();
        write_mark(&home, "app", "s-1", &["b".into(), "a".into()]).unwrap();
        assert!(is_cancelled(&home, "app", "s-1"));
        assert!(!is_cancelled(&home, "app", "../s-1"));
        let now = timeutil::now_unix();
        let r = recent(&home, "app", now);
        assert_eq!(r.len(), 1);
        assert_eq!(r[0]["scenarios"], json!(["a", "b"]));
        assert!(recent(&home, "app", now + 8 * 24 * 3600).is_empty());
        let _ = fs::remove_dir_all(&home);
    }

    #[test]
    fn running_reads_scenario_and_runs_only_while_alive() {
        let d = tmp("running");
        assert!(running_scenarios(&d).is_empty());
        fs::create_dir_all(d.join(".kantoku")).unwrap();
        let me = std::process::id();
        fs::write(
            d.join(hold::RUNNING_FILE),
            format!(r#"{{"pid":{me},"scenario":"a","runs":["b",{{"scenario":"c"}}]}}"#),
        )
        .unwrap();
        assert_eq!(running_scenarios(&d), vec!["a", "b", "c"]);
        fs::write(d.join(hold::RUNNING_FILE), r#"{"pid":0,"scenario":"a"}"#).unwrap();
        assert!(running_scenarios(&d).is_empty());
        let _ = fs::remove_dir_all(&d);
    }

    #[test]
    fn rendered_lines_name_the_scenario_and_reason() {
        let v = json!({
            "ok": true, "project": "app", "session": "s-1", "held": null,
            "cancelled": [{"scenario": "a", "from": "queue"}],
            "not_cancelled": [{"scenario": "b", "reason": "running"}],
            "error": null,
        });
        let t = render(&v);
        assert!(t
            .lines()
            .any(|l| l.contains("取り消した") && l.contains("a")));
        assert!(t.lines().any(|l| l.contains("b") && l.contains("running")));
    }

    /// 偽の kantoku（`queue` のファイルが順番待ち。`--dequeue` で外す）と偽の sakka（`sessions` のファイル）。
    /// どちらも呼ばれた引数を `<d>/calls.log` に残す。
    fn fake_tools(d: &Path) -> Tools {
        use std::os::unix::fs::PermissionsExt;
        let kantoku = d.join("kantoku");
        fs::write(
            &kantoku,
            format!(
                "#!/bin/sh\necho \"kantoku $@\" >> '{d}/calls.log'\n\
                 case \"$1 $2\" in\n\
                 'fix --queue') q=$(cat '{d}/queue' 2>/dev/null); echo \"{{\\\"queue\\\":[$q]}}\";;\n\
                 'fix --dequeue') if grep -q \"\\\"$3\\\"\" '{d}/queue' 2>/dev/null; then : > '{d}/queue'; \
                   echo '{{\"outcome\":\"removed\"}}'; else echo '{{\"outcome\":\"not_queued\"}}'; exit 1; fi;;\n\
                 esac\n",
                d = d.display()
            ),
        )
        .unwrap();
        let sakka = d.join("sakka");
        fs::write(
            &sakka,
            format!(
                "#!/bin/sh\necho \"sakka $@\" >> '{d}/calls.log'\n\
                 cat '{d}/sakka-sessions.json' 2>/dev/null || echo '{{\"sessions\":[]}}'\n",
                d = d.display()
            ),
        )
        .unwrap();
        for f in [&kantoku, &sakka] {
            fs::set_permissions(f, fs::Permissions::from_mode(0o755)).unwrap();
        }
        Tools {
            sakka: sakka.to_string_lossy().into_owned(),
            kantoku: kantoku.to_string_lossy().into_owned(),
            sakka_env: Vec::new(),
            waiter_exe: None,
        }
    }

    fn setup(name: &str) -> (PathBuf, Tools, Vec<Project>) {
        let d = tmp(name);
        let tools = fake_tools(&d);
        let app = d.join("app");
        fs::create_dir_all(&app).unwrap();
        let projects = vec![Project {
            name: "app".into(),
            path: app,
        }];
        ledger::record(
            &d,
            "app",
            "s-1",
            &["+ session-rename [P3]: 名前を変える".to_string()],
        );
        (d, tools, projects)
    }

    fn session_args(s: &str) -> CancelArgs {
        CancelArgs {
            project: "app".into(),
            target: Target::Session(s.into()),
            json: true,
        }
    }

    fn calls(d: &Path) -> String {
        fs::read_to_string(d.join("calls.log")).unwrap_or_default()
    }

    #[test]
    fn a_queued_row_is_dequeued_and_the_session_is_marked() {
        let (d, tools, projects) = setup("queue");
        fs::write(d.join("queue"), r#"{"scenario":"session-rename"}"#).unwrap();
        let v = run(&session_args("s-1"), &d, &projects, &tools).unwrap();
        assert_eq!(v["ok"], json!(true));
        assert_eq!(v["session"], json!("s-1"));
        assert_eq!(v["held"], Value::Null);
        assert_eq!(
            v["cancelled"],
            json!([{"scenario": "session-rename", "from": "queue"}])
        );
        assert_eq!(v["not_cancelled"], json!([]));
        assert!(calls(&d).contains("fix --dequeue session-rename"));
        assert!(is_cancelled(&d, "app", "s-1"));
        assert_eq!(
            recent(&d, "app", timeutil::now_unix())[0]["scenarios"],
            json!(["session-rename"])
        );
        // プロジェクトの中には何も置かない
        assert_eq!(fs::read_dir(&projects[0].path).unwrap().count(), 0);
        let _ = fs::remove_dir_all(&d);
    }

    #[test]
    fn a_running_row_is_not_cancelled_nor_dequeued() {
        let (d, tools, projects) = setup("running-row");
        fs::write(d.join("queue"), r#"{"scenario":"session-rename"}"#).unwrap();
        let root = &projects[0].path;
        fs::create_dir_all(root.join(".kantoku")).unwrap();
        fs::write(
            root.join(hold::RUNNING_FILE),
            format!(
                r#"{{"pid":{},"scenario":"session-rename","ends_by":"2000-01-01T00:00:00+09:00"}}"#,
                std::process::id()
            ),
        )
        .unwrap();
        let v = run(&session_args("s-1"), &d, &projects, &tools).unwrap();
        assert_eq!(v["cancelled"], json!([]));
        assert_eq!(
            v["not_cancelled"],
            json!([{"scenario": "session-rename", "reason": "running"}])
        );
        assert!(!calls(&d).contains("--dequeue"));
        assert!(!is_cancelled(&d, "app", "s-1"));
        let _ = fs::remove_dir_all(&d);
    }

    #[test]
    fn waiting_rows_and_open_questions_are_cancelled_and_never_enqueued() {
        // 待ち合わせ
        let (d, tools, projects) = setup("wait");
        let now = timeutil::now_unix();
        enqueue_wait::add(
            &d,
            "app",
            "session-rename",
            "s-1",
            now,
            enqueue_wait::DEFAULT_MAX_WAIT,
        )
        .unwrap();
        let v = run(&session_args("s-1"), &d, &projects, &tools).unwrap();
        assert_eq!(
            v["cancelled"],
            json!([{"scenario": "session-rename", "from": "wait"}])
        );
        assert!(enqueue_wait::list(&d, "app").is_empty());
        // 取り消したあとで待つ行が残っていても（あいだに覚えた）、待つ役は入れずにやめる
        enqueue_wait::add(
            &d,
            "app",
            "session-rename",
            "s-1",
            now,
            enqueue_wait::DEFAULT_MAX_WAIT,
        )
        .unwrap();
        assert_eq!(
            enqueue_wait::tick(&d, &projects[0], &tools, now),
            enqueue_wait::Tick::Empty
        );
        assert!(!calls(&d).contains("fix --enqueue"));
        let _ = fs::remove_dir_all(&d);

        // 質問が残っている
        let (d, tools, projects) = setup("questions");
        fs::write(
            d.join("sakka-sessions.json"),
            r#"{"sessions":[{"session":"s-1","questions":[{"id":"q1"}]}]}"#,
        )
        .unwrap();
        let v = run(&session_args("s-1"), &d, &projects, &tools).unwrap();
        assert_eq!(
            v["cancelled"],
            json!([{"scenario": "session-rename", "from": "questions"}])
        );
        assert!(is_cancelled(&d, "app", "s-1"));
        let _ = fs::remove_dir_all(&d);
    }

    #[test]
    fn a_finished_row_is_not_waiting_and_unknown_ids_are_refused() {
        let (d, tools, projects) = setup("refuse");
        let v = run(&session_args("s-1"), &d, &projects, &tools).unwrap();
        assert_eq!(v["cancelled"], json!([]));
        assert_eq!(
            v["not_cancelled"],
            json!([{"scenario": "session-rename", "reason": "not_waiting"}])
        );
        assert!(!is_cancelled(&d, "app", "s-1"));
        let e = run(&session_args("no-such-session"), &d, &projects, &tools).unwrap_err();
        assert!(e.0.contains("no-such-session"), "{}", e.0);
        let mut a = session_args("s-1");
        a.project = "nope".into();
        let e = run(&a, &d, &projects, &tools).unwrap_err();
        assert!(e.0.contains("nope"), "{}", e.0);
        let e = run(
            &CancelArgs {
                project: "app".into(),
                target: Target::Held("h-1".into()),
                json: true,
            },
            &d,
            &projects,
            &tools,
        )
        .unwrap_err();
        assert!(e.0.contains("h-1"), "{}", e.0);
        let _ = fs::remove_dir_all(&d);
    }

    #[test]
    fn a_held_request_is_removed() {
        let (d, tools, projects) = setup("held");
        let h = hold::put(&d, &projects[0], "名前を変えたい", &json!({})).unwrap();
        let v = run(
            &CancelArgs {
                project: "app".into(),
                target: Target::Held(h.id.clone()),
                json: true,
            },
            &d,
            &projects,
            &tools,
        )
        .unwrap();
        assert_eq!(v["held"], json!({"id": h.id, "cancelled": true}));
        assert_eq!(v["session"], Value::Null);
        assert!(hold::list(&d, "app").is_empty());
        assert!(calls(&d).is_empty());
        let _ = fs::remove_dir_all(&d);
    }

    #[test]
    fn answering_a_cancelled_session_is_refused_without_calling_sakka() {
        let (d, tools, projects) = setup("answer");
        write_mark(&d, "app", "s-1", &["session-rename".into()]).unwrap();
        let a = crate::answer::parse_args(&strings(&[
            "app",
            "--id",
            "q1",
            "--yes",
            "--session",
            "s-1",
            "--json",
        ]))
        .unwrap()
        .unwrap();
        let e = crate::answer::run(&a, None, &d, &projects, &tools).unwrap_err();
        assert!(e.0.contains("取り消し"), "{}", e.0);
        assert!(calls(&d).is_empty());
        let _ = fs::remove_dir_all(&d);
    }
}
