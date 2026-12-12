//! 入れる待つ役: あとで解ける理由で順番待ちに入れなかった行を覚えておき、入れられるようになったら入れる。
//!
//! - `gekidan ask`・`gekidan answer`・預かりの待つ役が、頼んだ回の行を順番待ちに入れなかったとき、
//!   理由がペルソナの承認待ちか、`kantoku fix --enqueue` が断ったことなら、その行（シナリオと問答の id）を
//!   待つ行として `<登録の置き場>/enqueue-wait/<プロジェクトの名前>/waiting/<シナリオ>.json` に覚える。
//!   質問が残って入れなかった行と、「読んでから入れる」設定（`enqueue` が `review`）の回の行は覚えない。
//! - 覚えたとき、入口は待つ役（`gekidan __enqueue-wait <名前>`）のプロセスを 1 つ起こす（動いていれば起こさない）。
//! - 待つ役は `GEKIDAN_ENQUEUE_POLL`（`1s`・`2m` の形、既定 1 分）ごとに待つ行を確かめる。`gekidan status` の
//!   「順番待ちに入れられる行」と同じく、その問答に質問が残っておらず、順番待ちにまだ無く、
//!   `kantoku fix --enqueue <シナリオ> --check --json` が `would_add` と答えたときだけ、
//!   `kantoku fix --enqueue <シナリオ> --root <場所> --json` で入れる（入った理由は「作る」）。
//!   `already` なら入れずに待つのをやめ、`refused` なら待ち続ける。
//! - 設定 `<登録の置き場>/config.json` は確かめるたびに読み直し、`enqueue` が `review` のあいだは入れない。
//! - 待つ行は、待ち始めてから `GEKIDAN_ENQUEUE_MAX_WAIT`（`2s`・`3h`・`7d` の形、既定 7 日）が過ぎたら、
//!   入れずに待つのをやめる。待つ行が無くなったら、登録や登録の置き場が無くなったら、待つ役は終わる。
//! - 待つ役は順番待ちに入れるだけで、承認も人の確認も記録せず、Sakka も呼ばず、台本のファイルを読み書きせず、
//!   commit もしない。自分の記録（待つ行・入れた行・待つのをやめた行）は登録の置き場の下にだけ書く。
//! - 中から呼ばれた印 `GEKIDAN_INSIDE_RUN` があると、待つ役は何も入れずに終わる。

use crate::ask::{self, EnqueueMode, Tools, INSIDE_RUN_ENV};
use crate::hold;
use crate::registry::{self, Project};
use crate::timeutil;
use serde_json::{json, Value};
use std::fs;
use std::os::unix::process::CommandExt;
use std::path::{Path, PathBuf};
use std::process::{Command, Stdio};
use std::time::Duration;

/// 待つ役の置き場（登録の置き場の中）。
pub const WAIT_DIR: &str = "enqueue-wait";
/// 待つ行の置き場（プロジェクトの置き場の中）。
const WAITING_DIR: &str = "waiting";
/// 入口の待つ役が入れた行の記録（1 行 1 つの JSON）。
const AUTO_LOG: &str = "auto_enqueued.jsonl";
/// 待つのをやめた行の記録（1 行 1 つの JSON）。
const STOPPED_LOG: &str = "stopped.jsonl";
/// 待つ役の動きの記録。
const WAITER_LOG: &str = "waiter.log";
/// 見る間隔を変える環境変数。
pub const POLL_ENV: &str = "GEKIDAN_ENQUEUE_POLL";
/// 見る間隔の既定（1 分）。
pub const DEFAULT_POLL: Duration = Duration::from_secs(60);
/// 待つ長さを変える環境変数。
pub const MAX_WAIT_ENV: &str = "GEKIDAN_ENQUEUE_MAX_WAIT";
/// 待つ長さの既定（7 日）。
pub const DEFAULT_MAX_WAIT: Duration = Duration::from_secs(7 * 24 * 3600);
/// 入れた行を status に出す範囲（日）。
pub const AUTO_DAYS: i64 = 7;
/// 待つ役のサブコマンド（人は打たない）。
pub const WAIT_SUBCOMMAND: &str = "__enqueue-wait";
/// `write_round` が返事に付ける、待つ行にできる行（`settle` が取り除く。外には出ない）。
pub(crate) const WAITABLE_KEY: &str = "_waitable";

/// 1 つの待つ行。
#[derive(Debug, Clone)]
pub struct Row {
    pub scenario: String,
    pub session: String,
    pub since: String,
    pub until: String,
    file: PathBuf,
}

impl Row {
    /// `gekidan status` の `progress.enqueue_waiting` の 1 つ。
    pub fn status_json(&self) -> Value {
        json!({
            "scenario": self.scenario,
            "session": self.session,
            "since": self.since,
            "until": self.until,
        })
    }
}

/// そのプロジェクトの待つ役の置き場。
pub fn project_dir(home: &Path, name: &str) -> PathBuf {
    home.join(WAIT_DIR).join(hold::dir_name(name))
}

/// シナリオの id がファイル名に使える形か（英数字・`-`・`_`・`.`、英数字で始まる）。
fn safe_id(id: &str) -> bool {
    id.starts_with(|c: char| c.is_ascii_alphanumeric())
        && id
            .chars()
            .all(|c| c.is_ascii_alphanumeric() || matches!(c, '-' | '_' | '.'))
}

fn read_row(file: &Path) -> Option<Row> {
    let v: Value = serde_json::from_str(&fs::read_to_string(file).ok()?).ok()?;
    let get = |k: &str| v.get(k).and_then(Value::as_str).unwrap_or("").to_string();
    let scenario = get("scenario");
    if scenario.is_empty() {
        return None;
    }
    Some(Row {
        scenario,
        session: get("session"),
        since: get("since"),
        until: get("until"),
        file: file.to_path_buf(),
    })
}

/// そのプロジェクトの待つ行（待ち始めた順）。読めないファイルは飛ばす。
pub fn list(home: &Path, name: &str) -> Vec<Row> {
    let dir = project_dir(home, name).join(WAITING_DIR);
    let Ok(rd) = fs::read_dir(&dir) else {
        return Vec::new();
    };
    let mut rows: Vec<Row> = rd
        .filter_map(Result::ok)
        .map(|e| e.path())
        .filter(|p| {
            let n = p
                .file_name()
                .map(|n| n.to_string_lossy().into_owned())
                .unwrap_or_default();
            !n.starts_with('.') && n.ends_with(".json")
        })
        .filter_map(|f| read_row(&f))
        .collect();
    rows.sort_by(|a, b| (&a.since, &a.scenario).cmp(&(&b.since, &b.scenario)));
    rows
}

/// 行を待つ行として覚える（同じシナリオがもう待っていれば、問答と期限を新しくする）。
pub fn add(
    home: &Path,
    name: &str,
    scenario: &str,
    session: &str,
    now: i64,
    max_wait: Duration,
) -> Result<Row, String> {
    if !safe_id(scenario) {
        return Err(format!("シナリオの id「{scenario}」は待つ行にできません"));
    }
    let file = project_dir(home, name)
        .join(WAITING_DIR)
        .join(format!("{scenario}.json"));
    let until = now.saturating_add(i64::try_from(max_wait.as_secs()).unwrap_or(i64::MAX / 2));
    let v = json!({
        "scenario": scenario,
        "session": session,
        "project": name,
        "since": timeutil::rfc3339_utc(now),
        "until": timeutil::rfc3339_utc(until),
    });
    hold::write_json_atomic(&file, &v)?;
    read_row(&file).ok_or_else(|| format!("待つ行 {} が読み返せません", file.display()))
}

fn remove(row: &Row) {
    // 無くなっていればそれでよい
    let _ = fs::remove_file(&row.file);
}

/// `gekidan cancel` で取り消した行を、待ち合わせから外す（待つのをやめた記録に理由「取り消した」で残す）。
pub fn cancel_row(home: &Path, name: &str, row: &Row) {
    stop(
        home,
        name,
        row,
        "gekidan cancel で取り消した",
        timeutil::now_unix(),
    );
}

fn append_jsonl(file: &Path, v: &Value) {
    use std::io::Write;
    if let Some(dir) = file.parent() {
        let _ = fs::create_dir_all(dir);
    }
    if let Ok(mut f) = fs::OpenOptions::new().create(true).append(true).open(file) {
        let _ = writeln!(f, "{}", serde_json::to_string(v).expect("JSON にできる"));
    }
}

fn read_jsonl(file: &Path) -> Vec<Value> {
    fs::read_to_string(file)
        .unwrap_or_default()
        .lines()
        .filter_map(|l| serde_json::from_str::<Value>(l).ok())
        .filter(Value::is_object)
        .collect()
}

/// 直近 7 日に入口の待つ役が入れた行（`scenario`・`session`・`at`）。
pub fn auto_enqueued(home: &Path, name: &str, now: i64) -> Vec<Value> {
    let since = now - AUTO_DAYS * 24 * 3600;
    read_jsonl(&project_dir(home, name).join(AUTO_LOG))
        .into_iter()
        .filter(|v| {
            v.get("at")
                .and_then(Value::as_str)
                .and_then(timeutil::parse_rfc3339)
                .is_some_and(|t| t >= since)
        })
        .map(|v| {
            json!({
                "scenario": v.get("scenario").cloned().unwrap_or(Value::Null),
                "session": v.get("session").cloned().unwrap_or(Value::Null),
                "at": v.get("at").cloned().unwrap_or(Value::Null),
            })
        })
        .collect()
}

/// 待つのをやめた（理由つき）。
fn stop(home: &Path, name: &str, row: &Row, why: &str, now: i64) {
    append_jsonl(
        &project_dir(home, name).join(STOPPED_LOG),
        &json!({
            "scenario": row.scenario,
            "session": row.session,
            "since": row.since,
            "at": timeutil::rfc3339_utc(now),
            "reason": why,
        }),
    );
    remove(row);
    log(
        &project_dir(home, name),
        &format!("{}: 待つのをやめました（{why}）", row.scenario),
    );
}

fn log(dir: &Path, line: &str) {
    use std::io::Write;
    let _ = fs::create_dir_all(dir);
    if let Ok(mut f) = fs::OpenOptions::new()
        .create(true)
        .append(true)
        .open(dir.join(WAITER_LOG))
    {
        let _ = writeln!(f, "{} {line}", timeutil::rfc3339_utc(timeutil::now_unix()));
    }
}

/// 動いている待つ役の pid。
pub fn live_waiter(home: &Path, name: &str) -> Option<u32> {
    hold::read_waiter(&project_dir(home, name)).filter(|pid| hold::pid_alive(*pid))
}

/// 待つ行があって待つ役がいなければ、待つ役を起こす。待つ役の pid を返す（待つ行が無ければ None）。
pub fn ensure_waiter(home: &Path, p: &Project, exe: &Path) -> Result<Option<u32>, String> {
    if list(home, &p.name).is_empty() {
        return Ok(None);
    }
    if let Some(pid) = live_waiter(home, &p.name) {
        return Ok(Some(pid));
    }
    // 起動が Text file busy（ETXTBSY）で失敗したら、少し待って上限の回数までやり直す
    // （ask::retrying_busy。並列のテストで、ほかのスレッドが作った子プロセスが
    // 書き込み用の口をまだ持っていることがあるため）。
    let child = ask::retrying_busy(|| {
        Command::new(exe)
            .arg(WAIT_SUBCOMMAND)
            .arg(&p.name)
            .current_dir("/")
            .stdin(Stdio::null())
            .stdout(Stdio::null())
            .stderr(Stdio::null())
            // 端末の Ctrl-C などで一緒に止まらないように、自分のプロセスグループにする
            .process_group(0)
            .spawn()
    })
    .map_err(|e| {
        format!(
            "入れる待つ役（{} {WAIT_SUBCOMMAND}）を起こせません: {e}",
            exe.display()
        )
    })?;
    let pid = child.id();
    drop(child);
    hold::write_waiter(&project_dir(home, &p.name), pid)?;
    Ok(Some(pid))
}

/// 長さを読む（`500ms`・`1s`・`2m`・`3h`・`7d`・数だけなら秒）。読めなければ None。
pub fn parse_span(s: &str) -> Option<Duration> {
    let s = s.trim();
    let (num, unit) = match s.find(|c: char| !c.is_ascii_digit() && c != '.') {
        Some(i) => (&s[..i], s[i..].trim()),
        None => (s, "s"),
    };
    let n: f64 = num.parse().ok()?;
    if !n.is_finite() || n <= 0.0 {
        return None;
    }
    let secs = match unit {
        "ms" => n / 1000.0,
        "s" | "" => n,
        "m" => n * 60.0,
        "h" => n * 3600.0,
        "d" => n * 86400.0,
        _ => return None,
    };
    Some(Duration::from_secs_f64(secs))
}

fn env_span(key: &str, default: Duration) -> Duration {
    std::env::var(key)
        .ok()
        .and_then(|s| parse_span(&s))
        .unwrap_or(default)
}

/// 環境の `GEKIDAN_ENQUEUE_POLL`（無い・読めないときは 1 分）。
pub fn poll_interval() -> Duration {
    env_span(POLL_ENV, DEFAULT_POLL)
}

/// 環境の `GEKIDAN_ENQUEUE_MAX_WAIT`（無い・読めないときは 7 日）。
pub fn max_wait() -> Duration {
    env_span(MAX_WAIT_ENV, DEFAULT_MAX_WAIT)
}

/// `ask`・`answer` の返事の、待つ行にできる行を待つ行として覚え、待つ役を起こして、
/// 返事に `enqueue_wait`（待つ行が無ければ `null`）を入れる。`exe` が None なら待つ役は起こさない。
/// 待つ行が前から残っていて待つ役がいなければ、起こし直す。
pub fn settle(home: &Path, p: &Project, v: &mut Value, exe: Option<&Path>) {
    let Some(o) = v.as_object_mut() else {
        return;
    };
    let waitable: Vec<String> = o
        .remove(WAITABLE_KEY)
        .and_then(|w| w.as_array().cloned())
        .unwrap_or_default()
        .iter()
        .filter_map(Value::as_str)
        .map(str::to_string)
        .collect();
    let session = o
        .get("session")
        .and_then(Value::as_str)
        .unwrap_or("")
        .to_string();
    let now = timeutil::now_unix();
    let span = max_wait();
    // 取り消した問答の行は待たない
    let waitable: Vec<String> = if crate::cancel::is_cancelled(home, &p.name, &session) {
        Vec::new()
    } else {
        waitable
    };
    let mut rows: Vec<Row> = Vec::new();
    let mut errors: Vec<String> = Vec::new();
    for id in &waitable {
        match add(home, &p.name, id, &session, now, span) {
            Ok(r) => rows.push(r),
            Err(e) => errors.push(e),
        }
    }
    let (pid, waiter_error) = match exe {
        None => (None, None),
        Some(exe) => match ensure_waiter(home, p, exe) {
            Ok(pid) => (pid, None),
            Err(e) => (None, Some(e)),
        },
    };
    let wait = if rows.is_empty() && errors.is_empty() {
        Value::Null
    } else {
        let until = rows.iter().map(|r| r.until.clone()).max();
        let mut w = json!({
            "scenarios": rows.iter().map(|r| r.scenario.clone()).collect::<Vec<_>>(),
            "session": session,
            "waiter_pid": pid,
            "until": until,
        });
        if let Some(e) = waiter_error {
            w["waiter_error"] = json!(e);
        }
        if !errors.is_empty() {
            w["error"] = json!(errors.join("; "));
        }
        w
    };
    o.insert("enqueue_wait".into(), wait);
}

/// 1 回確かめた結果。
#[derive(Debug, PartialEq, Eq)]
pub enum Tick {
    /// 待つ行が残っている。
    Waiting,
    /// 待つ行が無くなった。
    Empty,
}

/// 順番待ちにいまあるシナリオ（`kantoku fix --queue --json`）。読めなければ None。
pub(crate) fn queued(p: &Project, tools: &Tools) -> Option<Vec<String>> {
    let root = p.path.to_string_lossy().into_owned();
    let r = ask::run_tool(
        &p.path,
        &tools.kantoku,
        &["fix", "--queue", "--json", "--root", &root],
    )
    .ok()?;
    if r.code != Some(0) {
        return None;
    }
    let v: Value = serde_json::from_str(r.stdout.trim()).ok()?;
    Some(
        v.get("queue")?
            .as_array()?
            .iter()
            .filter_map(|q| q.get("scenario").and_then(Value::as_str))
            .map(str::to_string)
            .collect(),
    )
}

/// 質問が残っている問答の id（`sakka sessions --json`。読むだけ）。読めなければ None。
pub(crate) fn open_sessions(p: &Project, tools: &Tools) -> Option<Vec<String>> {
    let root = p.path.to_string_lossy().into_owned();
    let r = ask::run_tool(
        &p.path,
        &tools.sakka,
        &["sessions", "--json", "--root", &root],
    )
    .ok()?;
    if r.code != Some(0) {
        return None;
    }
    let v: Value = serde_json::from_str(r.stdout.trim()).ok()?;
    Some(
        v.get("sessions")?
            .as_array()?
            .iter()
            .filter(|se| {
                se.get("questions")
                    .and_then(Value::as_array)
                    .is_some_and(|q| !q.is_empty())
            })
            .filter_map(|se| se.get("session").and_then(Value::as_str))
            .map(str::to_string)
            .collect(),
    )
}

fn outcome(r: &ask::Ran) -> String {
    serde_json::from_str::<Value>(r.stdout.trim())
        .ok()
        .and_then(|v| v.get("outcome").and_then(Value::as_str).map(str::to_string))
        .unwrap_or_default()
}

/// 待つ行を 1 回確かめ、入れられるものを入れる。
pub fn tick(home: &Path, p: &Project, tools: &Tools, now: i64) -> Tick {
    let name = p.name.as_str();
    let dir = project_dir(home, name);
    let mut rows: Vec<Row> = Vec::new();
    for r in list(home, name) {
        let expired = timeutil::parse_rfc3339(&r.until).is_some_and(|u| now >= u);
        if expired {
            stop(home, name, &r, "待つ期限が過ぎた", now);
        } else {
            rows.push(r);
        }
    }
    if rows.is_empty() {
        return Tick::Empty;
    }
    // 「入れない」設定（プロジェクトの設定か全体の設定）のあいだは入れずに待つ（読めない設定も、入れずに待つ）。
    // 確かめるたびに読み直す
    match ask::resolve_mode(home, name).map(|m| m.mode) {
        Ok(EnqueueMode::Now) => {}
        Ok(EnqueueMode::Review) => return Tick::Waiting,
        Err(e) => {
            log(&dir, &format!("設定が読めないので入れずに待ちます: {e}"));
            return Tick::Waiting;
        }
    }
    let Some(queue) = queued(p, tools) else {
        return Tick::Waiting;
    };
    let Some(open) = open_sessions(p, tools) else {
        return Tick::Waiting;
    };
    let root = p.path.to_string_lossy().into_owned();
    for r in rows {
        if crate::cancel::is_cancelled(home, name, &r.session) {
            stop(home, name, &r, "gekidan cancel で取り消した", now);
            continue;
        }
        if open.contains(&r.session) {
            continue;
        }
        if queue.contains(&r.scenario) {
            stop(home, name, &r, "もう順番待ちに入っている", now);
            continue;
        }
        let check = ask::run_tool(
            &p.path,
            &tools.kantoku,
            &[
                "fix",
                "--enqueue",
                &r.scenario,
                "--check",
                "--json",
                "--root",
                &root,
            ],
        );
        match check.as_ref().map(outcome).as_deref() {
            Ok("would_add") => {}
            Ok("already") => {
                stop(home, name, &r, "もう順番待ちに入っている", now);
                continue;
            }
            _ => continue,
        }
        // 確かめているあいだに取り消されていたら、入れない
        if crate::cancel::is_cancelled(home, name, &r.session) || !r.file.exists() {
            if r.file.exists() {
                stop(home, name, &r, "gekidan cancel で取り消した", now);
            }
            continue;
        }
        let Ok(added) = ask::run_tool(
            &p.path,
            &tools.kantoku,
            &["fix", "--enqueue", &r.scenario, "--root", &root, "--json"],
        ) else {
            continue;
        };
        match outcome(&added).as_str() {
            "added" if added.code == Some(0) => {
                append_jsonl(
                    &dir.join(AUTO_LOG),
                    &json!({
                        "scenario": r.scenario,
                        "session": r.session,
                        "since": r.since,
                        "at": timeutil::rfc3339_utc(timeutil::now_unix()),
                        "reason": "build",
                    }),
                );
                remove(&r);
                log(
                    &dir,
                    &format!("{}: 順番待ちに入れました（作る）", r.scenario),
                );
            }
            "already" => stop(home, name, &r, "もう順番待ちに入っている", now),
            _ => {}
        }
    }
    if list(home, name).is_empty() {
        Tick::Empty
    } else {
        Tick::Waiting
    }
}

/// 待つ役の本体（`gekidan __enqueue-wait <名前>`）。終了コードを返す。
pub fn wait_cmd(args: &[String]) -> u8 {
    // 修正ループや Sakka の実行の中から呼ばれたところでは、何も入れずに終わる
    if std::env::var(INSIDE_RUN_ENV).is_ok_and(|m| !m.trim().is_empty()) {
        return 2;
    }
    let Some(name) = args.first() else {
        return 2;
    };
    let Ok(home) = registry::home_dir() else {
        return 2;
    };
    let dir = project_dir(&home, name);
    let me = std::process::id();
    if !hold::take_waiter(&dir, me) {
        return 0;
    }
    let poll = poll_interval();
    let tools = Tools {
        waiter_exe: None,
        ..Tools::default()
    };
    log(&dir, &format!("入れる待つ役が動き始めました（pid {me}）"));
    loop {
        std::thread::sleep(poll);
        if !home.is_dir() {
            // 登録の置き場が無くなった（印も消えている）
            return 0;
        }
        let Some(p) = registry::load()
            .ok()
            .and_then(|ps| ps.into_iter().find(|p| &p.name == name))
        else {
            log(
                &dir,
                &format!("プロジェクト「{name}」の登録が無くなったので終わります"),
            );
            hold::release_waiter(&dir, me);
            return 0;
        };
        if tick(&home, &p, &tools, timeutil::now_unix()) == Tick::Empty {
            hold::release_waiter(&dir, me);
            // 手放すあいだに覚えた行があれば、続ける
            if !list(&home, name).is_empty() && hold::take_waiter(&dir, me) {
                continue;
            }
            log(
                &dir,
                &format!("待つ行が無くなったので終わります（pid {me}）"),
            );
            return 0;
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::os::unix::fs::PermissionsExt;

    fn tmp(name: &str) -> PathBuf {
        let d = std::env::temp_dir().join(format!(
            "gekidan-enqwait-test-{name}-{}-{}",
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
    fn spans_read_units_up_to_days() {
        assert_eq!(parse_span("1s"), Some(Duration::from_secs(1)));
        assert_eq!(parse_span("2m"), Some(Duration::from_secs(120)));
        assert_eq!(parse_span("3h"), Some(Duration::from_secs(3 * 3600)));
        assert_eq!(parse_span("7d"), Some(Duration::from_secs(7 * 86400)));
        assert_eq!(parse_span("500ms"), Some(Duration::from_millis(500)));
        assert_eq!(parse_span("0s"), None);
        assert_eq!(parse_span("soon"), None);
    }

    /// 偽の kantoku（`check` の答えと `queue` の中身をファイルで決める）と偽の sakka。
    fn fake_tools(d: &Path) -> Tools {
        let kantoku = d.join("kantoku");
        fs::write(
            &kantoku,
            format!(
                "#!/bin/sh\necho \"$@\" >> '{d}/kantoku.log'\n\
                 case \"$1 $2\" in\n\
                 'fix --queue') q=$(cat '{d}/queue' 2>/dev/null); echo \"{{\\\"queue\\\":[$q]}}\";;\n\
                 'fix --enqueue') o=$(cat '{d}/check' 2>/dev/null || echo refused)\n\
                   if [ \"$4\" = --check ]; then echo \"{{\\\"outcome\\\":\\\"$o\\\"}}\"; exit 0; fi\n\
                   if [ \"$o\" = would_add ]; then echo \"{{\\\"scenario\\\":\\\"$3\\\"}}\" > '{d}/queue'; echo '{{\"outcome\":\"added\"}}'; exit 0; fi\n\
                   echo \"{{\\\"outcome\\\":\\\"$o\\\"}}\"; exit 5;;\n\
                 esac\n",
                d = d.display()
            ),
        )
        .unwrap();
        let sakka = d.join("sakka");
        fs::write(
            &sakka,
            format!(
                "#!/bin/sh\ncat '{d}/sessions' 2>/dev/null || echo '{{\"sessions\":[]}}'\n",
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

    fn project(d: &Path) -> Project {
        let app = d.join("app");
        fs::create_dir_all(&app).unwrap();
        Project {
            name: "app".into(),
            path: app,
        }
    }

    fn enqueue_calls(d: &Path) -> usize {
        fs::read_to_string(d.join("kantoku.log"))
            .unwrap_or_default()
            .lines()
            .filter(|l| l.starts_with("fix --enqueue") && !l.contains("--check"))
            .count()
    }

    #[test]
    fn a_refused_row_waits_and_is_enqueued_once_it_would_add() {
        let d = tmp("tick");
        let tools = fake_tools(&d);
        let p = project(&d);
        let now = timeutil::now_unix();
        add(&d, "app", "session-rename", "s-1", now, DEFAULT_MAX_WAIT).unwrap();
        // 断られているあいだは待ち続ける
        assert_eq!(tick(&d, &p, &tools, now), Tick::Waiting);
        assert_eq!(enqueue_calls(&d), 0);
        // 読んでから入れる設定のあいだは、入れられても入れない
        fs::write(d.join("check"), "would_add").unwrap();
        fs::write(d.join(ask::CONFIG_FILE), r#"{"enqueue":"review"}"#).unwrap();
        assert_eq!(tick(&d, &p, &tools, now), Tick::Waiting);
        assert_eq!(enqueue_calls(&d), 0);
        // 質問が残っている問答の行は入れない
        fs::write(d.join(ask::CONFIG_FILE), r#"{"enqueue":"now"}"#).unwrap();
        fs::write(
            d.join("sessions"),
            r#"{"sessions":[{"session":"s-1","questions":[{"id":"q1"}]}]}"#,
        )
        .unwrap();
        assert_eq!(tick(&d, &p, &tools, now), Tick::Waiting);
        assert_eq!(enqueue_calls(&d), 0);
        // 入れられるようになったら入れ、入れた行に残す
        fs::remove_file(d.join("sessions")).unwrap();
        assert_eq!(tick(&d, &p, &tools, now), Tick::Empty);
        assert_eq!(enqueue_calls(&d), 1);
        assert!(list(&d, "app").is_empty());
        let auto = auto_enqueued(&d, "app", timeutil::now_unix());
        assert_eq!(auto.len(), 1);
        assert_eq!(auto[0]["scenario"], json!("session-rename"));
        assert_eq!(auto[0]["session"], json!("s-1"));
        // プロジェクトの中には何も置かない
        assert_eq!(fs::read_dir(&p.path).unwrap().count(), 0);
        let _ = fs::remove_dir_all(&d);
    }

    #[test]
    fn expired_and_already_queued_rows_stop_without_enqueueing() {
        let d = tmp("stop");
        let tools = fake_tools(&d);
        let p = project(&d);
        let now = timeutil::now_unix();
        fs::write(d.join("check"), "would_add").unwrap();
        add(&d, "app", "a", "s-1", now - 10, Duration::from_secs(2)).unwrap();
        assert_eq!(tick(&d, &p, &tools, now), Tick::Empty);
        assert_eq!(enqueue_calls(&d), 0);
        fs::write(d.join("queue"), r#"{"scenario":"b"}"#).unwrap();
        add(&d, "app", "b", "s-2", now, DEFAULT_MAX_WAIT).unwrap();
        assert_eq!(tick(&d, &p, &tools, now), Tick::Empty);
        assert_eq!(enqueue_calls(&d), 0);
        assert!(auto_enqueued(&d, "app", now).is_empty());
        assert_eq!(
            read_jsonl(&project_dir(&d, "app").join(STOPPED_LOG)).len(),
            2
        );
        let _ = fs::remove_dir_all(&d);
    }

    #[test]
    fn settle_records_waitable_rows_and_hides_the_internal_key() {
        let d = tmp("settle");
        let p = project(&d);
        let mut v = json!({"session": "s-9", WAITABLE_KEY: ["session-rename"]});
        settle(&d, &p, &mut v, None);
        assert!(v.get(WAITABLE_KEY).is_none());
        assert_eq!(v["enqueue_wait"]["scenarios"], json!(["session-rename"]));
        assert!(v["enqueue_wait"]["until"].is_string());
        let rows = list(&d, "app");
        assert_eq!(rows.len(), 1);
        assert_eq!(rows[0].session, "s-9");
        let mut v = json!({"session": "s-10"});
        settle(&d, &p, &mut v, None);
        assert_eq!(v["enqueue_wait"], Value::Null);
        // 待つ役を起こさない（待つ行が無い）
        let empty = tmp("settle-empty");
        assert_eq!(
            ensure_waiter(&empty, &p, Path::new("/nonexistent")).unwrap(),
            None
        );
        let _ = fs::remove_dir_all(&d);
        let _ = fs::remove_dir_all(&empty);
    }
}
