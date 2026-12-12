//! 預かり: デーモンが修正ループを回しているあいだの頼みを、断らずに預かる。
//!
//! - `gekidan ask` の頼みで `sakka brief` が終了コード 75（回している）で断ったら、頼みの文を
//!   `<登録の置き場>/held/<プロジェクトの名前>/<id>.json` に預かる。
//! - 預けたとき、入口は待つ役（`gekidan __hold-wait <名前>`）のプロセスを 1 つ起こして終わる。
//!   待つ役は、プロジェクトの `.kantoku/auto-fix-running.json` が無くなるか古くなる（`pid` のプロセスが
//!   動いていない）のを見て、預かった頼みを預かった順に、頼むときと同じ流れで Sakka に書かせ、
//!   書けた預かりを消す。預かりが無くなったら終わる。見る間隔は `GEKIDAN_HOLD_POLL`（`1s` の形、既定 10 秒）。
//! - また 75 で断られたら預かりを残して待ち続ける。75 でない失敗のときは、失敗の理由を預かりに書き、
//!   その預かりを書くのをやめる（何度も書かない）。
//! - 待つ役がいない預かり（失敗の理由が無いもの）があれば、`gekidan status` と `gekidan ask` が待つ役を起こし直す。
//!
//! - `gekidan answer` の答えで `sakka answer` が 75 で断ったときも、答え（問答の id・`answers`・前の回の差分）を
//!   同じ置き場に `kind: "answer"` で預かり、待つ役が空いたときに `sakka answer` で書かせる。
//!
//! 待つ役の印は `<登録の置き場>/held/<名前>/.waiter.json`（`pid`）。台本のファイルは読み書きしない。

use crate::answer;
use crate::ask::{self, Tools, INSIDE_RUN_ENV};
use crate::ledger;
use crate::registry::{self, Project};
use crate::timeutil;
use serde_json::{json, Map, Value};
use std::fs;
use std::io::ErrorKind;
use std::os::unix::process::CommandExt;
use std::path::{Path, PathBuf};
use std::process::{Command, Stdio};
use std::time::Duration;

/// 預かりの置き場（登録の置き場の中）。
pub const HELD_DIR: &str = "held";
/// 待つ役の印。
const WAITER_FILE: &str = ".waiter.json";
/// 待つ役の記録（何を書かせたか）。
const WAITER_LOG: &str = "waiter.log";
/// 見る間隔を変える環境変数。
pub const POLL_ENV: &str = "GEKIDAN_HOLD_POLL";
/// 見る間隔の既定。
pub const DEFAULT_POLL: Duration = Duration::from_secs(10);
/// デーモンが回しているあいだの印（リポジトリのルートからの相対パス）。
pub const RUNNING_FILE: &str = ".kantoku/auto-fix-running.json";
/// 待つ役のサブコマンド（人は打たない）。
pub const WAIT_SUBCOMMAND: &str = "__hold-wait";
/// 頼んだときの Sakka の代役の指定を、預かりに残して、起こし直した待つ役でも同じにする。
/// 預かりに残して、待つ役が sakka に渡す環境（目印 DAIHON_AGENT は、代理の答えに目印の値を残すため）。
const CARRIED_ENV: &[&str] = &["SAKKA_AGENT_ONESHOT_CMD", "SAKKA_AGENT_CMD", "DAIHON_AGENT"];

/// 1 つの預かり。
#[derive(Debug, Clone)]
pub struct Held {
    pub id: String,
    /// `ask`（頼み）か `answer`（答え）。
    pub kind: String,
    pub at: String,
    pub text: String,
    pub error: Option<String>,
    pub env: Vec<(String, String)>,
    pub file: PathBuf,
    pub(crate) raw: Map<String, Value>,
}

impl Held {
    /// `gekidan status` の `progress.held` の 1 つ。
    pub fn status_json(&self) -> Value {
        json!({
            "id": self.id,
            "kind": self.kind,
            "at": self.at,
            "summary": summary(&self.text),
            "error": self.error,
        })
    }
}

/// 頼みの文の最初の行（空でない行）。
pub fn summary(text: &str) -> String {
    text.lines()
        .map(str::trim)
        .find(|l| !l.is_empty())
        .unwrap_or("")
        .to_string()
}

pub(crate) fn dir_name(name: &str) -> String {
    // `.`・`..` で始まる名前でも、置き場の外に出ないようにする
    if name.starts_with('.') {
        format!("_{name}")
    } else {
        name.to_string()
    }
}

/// そのプロジェクトの預かりの置き場。
pub fn project_dir(home: &Path, name: &str) -> PathBuf {
    home.join(HELD_DIR).join(dir_name(name))
}

pub(crate) fn write_json_atomic(file: &Path, v: &Value) -> Result<(), String> {
    let dir = file.parent().unwrap_or(Path::new("."));
    fs::create_dir_all(dir).map_err(|e| format!("{} が作れません: {e}", dir.display()))?;
    let name = file
        .file_name()
        .map(|n| n.to_string_lossy().into_owned())
        .unwrap_or_default();
    let tmp = dir.join(format!(".{name}.{}.tmp", std::process::id()));
    let text = serde_json::to_string_pretty(v).expect("JSON にできる") + "\n";
    fs::write(&tmp, text).map_err(|e| format!("{} に書けません: {e}", tmp.display()))?;
    fs::rename(&tmp, file).map_err(|e| {
        let _ = fs::remove_file(&tmp);
        format!("{} に書けません: {e}", file.display())
    })
}

fn read_held(file: &Path) -> Option<Held> {
    let text = fs::read_to_string(file).ok()?;
    let v: Value = serde_json::from_str(&text).ok()?;
    let raw = v.as_object()?.clone();
    let get = |k: &str| raw.get(k).and_then(Value::as_str).unwrap_or("").to_string();
    let env = raw
        .get("env")
        .and_then(Value::as_object)
        .map(|o| {
            o.iter()
                .filter_map(|(k, v)| Some((k.clone(), v.as_str()?.to_string())))
                .collect()
        })
        .unwrap_or_default();
    Some(Held {
        id: get("id"),
        kind: match get("kind").as_str() {
            "" => "ask".to_string(),
            k => k.to_string(),
        },
        at: get("at"),
        text: get("text"),
        error: raw
            .get("error")
            .and_then(Value::as_str)
            .filter(|e| !e.is_empty())
            .map(str::to_string),
        env,
        file: file.to_path_buf(),
        raw,
    })
}

/// そのプロジェクトの預かり（預かった順）。読めないファイルは飛ばす。
pub fn list(home: &Path, name: &str) -> Vec<Held> {
    let dir = project_dir(home, name);
    let Ok(rd) = fs::read_dir(&dir) else {
        return Vec::new();
    };
    let mut files: Vec<PathBuf> = rd
        .filter_map(Result::ok)
        .map(|e| e.path())
        .filter(|p| {
            let n = p
                .file_name()
                .map(|n| n.to_string_lossy().into_owned())
                .unwrap_or_default();
            !n.starts_with('.') && n.ends_with(".json")
        })
        .collect();
    files.sort();
    files.iter().filter_map(|f| read_held(f)).collect()
}

/// 失敗の理由が無い（まだ書かせる）預かりがあるか。
pub fn has_pending(home: &Path, name: &str) -> bool {
    list(home, name).iter().any(|h| h.error.is_none())
}

/// 頼みを預かる。`busy` は `sakka brief --json` の `busy`（`scenario`・`ends_by` など）。
pub fn put(home: &Path, p: &Project, text: &str, busy: &Value) -> Result<Held, String> {
    put_kind(home, p, "ask", text, busy, Map::new())
}

/// 答えを預かる。`text` は status に出す 1 行、`answers` は sakka answer に渡す答えのファイルの中身、
/// `prior` はその問答の前の回で足した・変えた行。
pub fn put_answer(
    home: &Path,
    p: &Project,
    session: &str,
    text: &str,
    answers: &Value,
    prior: &[String],
    busy: &Value,
) -> Result<Held, String> {
    let mut extra = Map::new();
    extra.insert("session".into(), json!(session));
    extra.insert("answers".into(), answers.clone());
    extra.insert("prior_changes".into(), json!(prior));
    put_kind(home, p, "answer", text, busy, extra)
}

fn put_kind(
    home: &Path,
    p: &Project,
    kind: &str,
    text: &str,
    busy: &Value,
    extra: Map<String, Value>,
) -> Result<Held, String> {
    let now_ms = std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .map(|d| d.as_millis())
        .unwrap_or(0);
    // 名前の順が預かった順になるように、桁をそろえる
    let id = format!("held-{now_ms:015}-{}", std::process::id());
    let at = timeutil::rfc3339_utc(timeutil::now_unix());
    let mut env = Map::new();
    for k in CARRIED_ENV {
        if let Ok(v) = std::env::var(k) {
            if !v.is_empty() {
                env.insert((*k).to_string(), json!(v));
            }
        }
    }
    let s = |k: &str| {
        busy.get(k)
            .and_then(Value::as_str)
            .unwrap_or("")
            .to_string()
    };
    let mut v = json!({
        "id": id,
        "kind": kind,
        "project": p.name,
        "path": p.path.to_string_lossy(),
        "at": at,
        "text": text,
        "busy": { "scenario": s("scenario"), "ends_by": s("ends_by"), "started_at": s("started_at") },
        "env": env,
        "error": null,
    });
    if let Some(o) = v.as_object_mut() {
        o.extend(extra);
    }
    let file = project_dir(home, &p.name).join(format!("{id}.json"));
    write_json_atomic(&file, &v)?;
    read_held(&file).ok_or_else(|| format!("預かり {} が読み返せません", file.display()))
}

/// 書けなかった理由を預かりに書く（その預かりは、もう書かせない）。
pub fn set_error(h: &Held, why: &str) -> Result<(), String> {
    let mut raw = h.raw.clone();
    raw.insert("error".into(), json!(why));
    raw.insert(
        "failed_at".into(),
        json!(timeutil::rfc3339_utc(timeutil::now_unix())),
    );
    write_json_atomic(&h.file, &Value::Object(raw))
}

/// 書けた預かりを消す。
pub fn remove(h: &Held) -> Result<(), String> {
    match fs::remove_file(&h.file) {
        Ok(()) => Ok(()),
        Err(e) if e.kind() == ErrorKind::NotFound => Ok(()),
        Err(e) => Err(format!("預かり {} が消せません: {e}", h.file.display())),
    }
}

/// `kill -0 <pid>` でプロセスが動いているかを確かめる。
pub fn pid_alive(pid: u32) -> bool {
    pid != 0
        && Command::new("kill")
            .args(["-0", &pid.to_string()])
            .stdin(Stdio::null())
            .stdout(Stdio::null())
            .stderr(Stdio::null())
            .status()
            .is_ok_and(|s| s.success())
}

/// デーモンが回しているか（印があり、`pid` のプロセスが動いている）。回していれば印の中身。
pub fn running(root: &Path) -> Option<Value> {
    let text = fs::read_to_string(root.join(RUNNING_FILE)).ok()?;
    let v: Value = serde_json::from_str(&text).ok()?;
    let pid = v.get("pid").and_then(Value::as_u64)?;
    let pid = u32::try_from(pid).ok()?;
    pid_alive(pid).then_some(v)
}

pub(crate) fn read_waiter(dir: &Path) -> Option<u32> {
    let text = fs::read_to_string(dir.join(WAITER_FILE)).ok()?;
    let v: Value = serde_json::from_str(&text).ok()?;
    u32::try_from(v.get("pid")?.as_u64()?).ok()
}

pub(crate) fn write_waiter(dir: &Path, pid: u32) -> Result<(), String> {
    write_json_atomic(
        &dir.join(WAITER_FILE),
        &json!({ "pid": pid, "started_at": timeutil::rfc3339_utc(timeutil::now_unix()) }),
    )
}

/// 動いている待つ役の pid。
pub fn live_waiter(home: &Path, name: &str) -> Option<u32> {
    read_waiter(&project_dir(home, name)).filter(|pid| pid_alive(*pid))
}

/// まだ書かせる預かりがあって待つ役がいなければ、待つ役を起こす。待つ役の pid を返す（預かりが無ければ None）。
pub fn ensure_waiter(home: &Path, p: &Project, exe: &Path) -> Result<Option<u32>, String> {
    if !has_pending(home, &p.name) {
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
            "待つ役（{} {WAIT_SUBCOMMAND}）を起こせません: {e}",
            exe.display()
        )
    })?;
    let pid = child.id();
    // 頼んだ側を待たせない（子は待たずに手放す）
    drop(child);
    write_waiter(&project_dir(home, &p.name), pid)?;
    Ok(Some(pid))
}

/// 見る間隔を読む（`1s`・`500ms`・`2m`・数だけなら秒）。読めなければ None。
pub fn parse_poll(s: &str) -> Option<Duration> {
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
        _ => return None,
    };
    Some(Duration::from_secs_f64(secs))
}

/// 環境の `GEKIDAN_HOLD_POLL`（無い・読めないときは 10 秒）。
pub fn poll_interval() -> Duration {
    std::env::var(POLL_ENV)
        .ok()
        .and_then(|s| parse_poll(&s))
        .unwrap_or(DEFAULT_POLL)
}

fn log(dir: &Path, line: &str) {
    use std::io::Write;
    if let Ok(mut f) = fs::OpenOptions::new()
        .create(true)
        .append(true)
        .open(dir.join(WAITER_LOG))
    {
        let _ = writeln!(f, "{} {line}", timeutil::rfc3339_utc(timeutil::now_unix()));
    }
}

/// 待つ役の印を自分のものにする。ほかの待つ役が動いていれば false。
pub(crate) fn take_waiter(dir: &Path, me: u32) -> bool {
    match read_waiter(dir) {
        Some(pid) if pid == me => true,
        Some(pid) if pid_alive(pid) => false,
        _ => write_waiter(dir, me).is_ok() && read_waiter(dir) == Some(me),
    }
}

pub(crate) fn release_waiter(dir: &Path, me: u32) {
    if read_waiter(dir) == Some(me) {
        let _ = fs::remove_file(dir.join(WAITER_FILE));
    }
}

/// 待つ役の本体（`gekidan __hold-wait <名前>`）。終了コードを返す。
pub fn wait_cmd(args: &[String]) -> u8 {
    // 修正ループや Sakka の実行の中から呼ばれたところでは、書かせない（目印 DAIHON_AGENT だけの秘書などは書かせる）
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
    if !take_waiter(&dir, me) {
        return 0;
    }
    let poll = poll_interval();
    log(&dir, &format!("待つ役が動き始めました（pid {me}）"));
    loop {
        std::thread::sleep(poll);
        let pending: Vec<Held> = list(&home, name)
            .into_iter()
            .filter(|h| h.error.is_none())
            .collect();
        if pending.is_empty() {
            release_waiter(&dir, me);
            // 手放すあいだに預けられた頼みがあれば、続ける
            if has_pending(&home, name) && take_waiter(&dir, me) {
                continue;
            }
            log(
                &dir,
                &format!("預かりが無くなったので終わります（pid {me}）"),
            );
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
            release_waiter(&dir, me);
            return 0;
        };
        if running(&p.path).is_some() {
            continue;
        }
        let mode = match ask::resolve_mode(&home, name) {
            Ok(m) => m,
            Err(e) => {
                for h in &pending {
                    let _ = set_error(h, &e);
                }
                continue;
            }
        };
        for h in pending {
            // 見ているあいだに gekidan cancel で外された預かりは、Sakka に渡さない
            if !h.file.exists() {
                log(&dir, &format!("{}: 取り消されたので渡しません", h.id));
                continue;
            }
            // 取り消した問答への答えは、Sakka に渡さない
            let held_session = h.raw.get("session").and_then(Value::as_str).unwrap_or("");
            if h.kind == "answer" && crate::cancel::is_cancelled(&home, name, held_session) {
                log(
                    &dir,
                    &format!("{}: 問答 {held_session} は取り消したので渡しません", h.id),
                );
                if let Err(e) = remove(&h) {
                    log(&dir, &e);
                }
                continue;
            }
            let tools = Tools {
                sakka_env: h.env.clone(),
                waiter_exe: None,
                ..Tools::default()
            };
            let v = if h.kind == "answer" {
                answer::write_held(&p, &h, mode, &tools)
            } else {
                ask::ask(&p, &h.text, mode, &tools)
            };
            if v.get("busy").is_some_and(Value::is_object) {
                // また回し始めた: 預かりを残して待ち続ける
                log(&dir, &format!("{}: まだ回しているので待ちます", h.id));
                break;
            }
            let mut v = v;
            ledger::record_round(&home, name, &v);
            // あとで解ける理由で入れなかった行は、入口の待つ役に覚えさせる
            let exe = std::env::current_exe().ok();
            crate::enqueue_wait::settle(&home, &p, &mut v, exe.as_deref());
            if v.get("ok") == Some(&json!(true)) {
                let enq = v.get("enqueued").cloned().unwrap_or(json!([]));
                log(
                    &dir,
                    &format!("{}: 書かせました（順番待ちに入れたもの: {enq}）", h.id),
                );
                if let Err(e) = remove(&h) {
                    log(&dir, &e);
                }
            } else {
                let why = v
                    .get("error")
                    .and_then(Value::as_str)
                    .filter(|e| !e.is_empty())
                    .unwrap_or("書けませんでした（理由が分かりません）")
                    .to_string();
                log(
                    &dir,
                    &format!("{}: 書けなかったので、やめます: {why}", h.id),
                );
                if let Err(e) = set_error(&h, &why) {
                    log(&dir, &e);
                }
            }
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn tmp(name: &str) -> PathBuf {
        let d = std::env::temp_dir().join(format!(
            "gekidan-hold-test-{name}-{}-{}",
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
    fn poll_reads_seconds_millis_and_minutes() {
        assert_eq!(parse_poll("1s"), Some(Duration::from_secs(1)));
        assert_eq!(parse_poll("500ms"), Some(Duration::from_millis(500)));
        assert_eq!(parse_poll("2m"), Some(Duration::from_secs(120)));
        assert_eq!(parse_poll("3"), Some(Duration::from_secs(3)));
        assert_eq!(parse_poll("0s"), None);
        assert_eq!(parse_poll("soon"), None);
    }

    #[test]
    fn holds_list_in_order_and_keep_errors() {
        let home = tmp("list");
        let p = Project {
            name: "app".into(),
            path: home.join("app"),
        };
        let busy = json!({"scenario":"session-handoff","ends_by":"2026-12-06T23:59:00+09:00"});
        let a = put(&home, &p, "一つ目 a-1\n詳しく", &busy).unwrap();
        std::thread::sleep(Duration::from_millis(5));
        let b = put(&home, &p, "二つ目 b-2", &busy).unwrap();
        let l = list(&home, "app");
        assert_eq!(
            l.iter().map(|h| h.id.clone()).collect::<Vec<_>>(),
            vec![a.id.clone(), b.id.clone()]
        );
        assert_eq!(l[0].status_json()["summary"], json!("一つ目 a-1"));
        assert_eq!(l[0].status_json()["error"], Value::Null);
        assert!(has_pending(&home, "app"));
        set_error(&l[0], "書けなかった").unwrap();
        remove(&l[1]).unwrap();
        let l = list(&home, "app");
        assert_eq!(l.len(), 1);
        assert_eq!(l[0].error.as_deref(), Some("書けなかった"));
        assert!(!has_pending(&home, "app"));
        // 待つ役を起こさない（書かせる預かりが無い）
        assert_eq!(
            ensure_waiter(&home, &p, Path::new("/nonexistent")).unwrap(),
            None
        );
        let _ = fs::remove_dir_all(&home);
    }

    #[test]
    fn a_stale_mark_is_not_running() {
        let d = tmp("mark");
        assert!(running(&d).is_none());
        fs::create_dir_all(d.join(".kantoku")).unwrap();
        fs::write(d.join(RUNNING_FILE), r#"{"pid":0,"scenario":"x"}"#).unwrap();
        assert!(running(&d).is_none());
        let me = std::process::id();
        fs::write(
            d.join(RUNNING_FILE),
            format!(r#"{{"pid":{me},"scenario":"x"}}"#),
        )
        .unwrap();
        assert_eq!(running(&d).unwrap()["scenario"], json!("x"));
        let _ = fs::remove_dir_all(&d);
    }

    #[test]
    fn names_starting_with_a_dot_stay_inside() {
        let home = Path::new("/h");
        assert_eq!(project_dir(home, ".."), PathBuf::from("/h/held/_.."));
        assert_eq!(project_dir(home, "app"), PathBuf::from("/h/held/app"));
    }
}
