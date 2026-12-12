//! `gekidan status`: 登録したプロジェクトごとに、進んでいることと自分待ちを集める。
//!
//! 3 つの道具（daihon・kantoku・sakka）を `PATH` から呼び、その `--json` を読むだけにする。
//! 台本のファイルは自分では読まず、どのファイルも書き換えない。
//! 道具が見つからない・失敗する・読めないときは、そのプロジェクトの `error` に足し、読めた分は出す。

use crate::registry::Project;
use crate::timeutil;
use serde_json::{json, Map, Value};
use std::io::ErrorKind;
use std::path::Path;
use std::process::{Command, Stdio};

/// 頼んで足した行・変えた行を出す範囲（日）。【仮決め】
pub const CHANGES_DAYS: i64 = 7;

/// 1 つのプロジェクトで道具を呼ぶ。見つからなかった道具は 2 回目から呼ばず、知らせも 1 回にする。
struct Runner<'a> {
    dir: &'a Path,
    missing: Vec<String>,
}

impl Runner<'_> {
    /// Ok(None) は、前に見つからなかった道具（知らせはもう出した）。
    fn json(&mut self, tool: &str, args: &[&str]) -> Result<Option<Value>, String> {
        if self.missing.iter().any(|m| m == tool) {
            return Ok(None);
        }
        match run_json(self.dir, tool, args) {
            Ok(v) => Ok(Some(v)),
            Err(Missing(e)) => {
                self.missing.push(tool.to_string());
                Err(e)
            }
            Err(Failed(e)) => Err(e),
        }
    }
}

enum RunError {
    Missing(String),
    Failed(String),
}
use RunError::{Failed, Missing};

/// 道具を 1 回呼んで、標準出力の JSON を読む。
fn run_json(dir: &Path, tool: &str, args: &[&str]) -> Result<Value, RunError> {
    let shown = format!("{tool} {}", args.join(" "));
    let out = Command::new(tool)
        .args(args)
        .current_dir(dir)
        .stdin(Stdio::null())
        .stdout(Stdio::piped())
        .stderr(Stdio::piped())
        .output()
        .map_err(|e| match e.kind() {
            ErrorKind::NotFound => Missing(format!(
                "{tool} が PATH に見つかりません（{shown} などを打てませんでした）"
            )),
            _ => Failed(format!("{shown} を起動できません: {e}")),
        })?;
    if !out.status.success() {
        let err = String::from_utf8_lossy(&out.stderr);
        let first = err
            .lines()
            .map(str::trim)
            .find(|l| !l.is_empty())
            .unwrap_or("");
        let code = out
            .status
            .code()
            .map(|c| c.to_string())
            .unwrap_or_else(|| "（シグナル）".into());
        return Err(Failed(format!(
            "{shown} が終了コード {code} で失敗しました: {}",
            one_line(first, 200)
        )));
    }
    serde_json::from_slice(&out.stdout)
        .map_err(|e| Failed(format!("{shown} の出力が JSON として読めません: {e}")))
}

fn one_line(s: &str, max: usize) -> String {
    let s: String = s.split_whitespace().collect::<Vec<_>>().join(" ");
    if s.chars().count() <= max {
        s
    } else {
        s.chars().take(max).collect::<String>() + "…"
    }
}

/// シェルにそのまま貼れる形にする。
pub fn sh_quote(s: &str) -> String {
    let safe = !s.is_empty()
        && s.chars()
            .all(|c| c.is_ascii_alphanumeric() || "/._-+:@,=%".contains(c));
    if safe {
        s.to_string()
    } else {
        format!("'{}'", s.replace('\'', r"'\''"))
    }
}

fn s<'a>(v: &'a Value, key: &str) -> &'a str {
    v.get(key).and_then(Value::as_str).unwrap_or("")
}

fn arr<'a>(v: &'a Value, key: &str) -> impl Iterator<Item = &'a Value> {
    v.get(key).and_then(Value::as_array).into_iter().flatten()
}

/// Sakka が台本を書いているあいだの印（プロジェクトのルートからの相対パス）。形は Sakka が決める。
pub const SAKKA_WRITING_FILE: &str = ".kantoku/sakka-writing.json";

/// Sakka が書いている最中なら `{command, started_at, pid}`、そうでなければ `null`。
/// 印のファイルを読むだけで、消さない・書き換えない。無い・読めない・`pid` のプロセスが動いていない（古い印）ときは `null`。
pub fn sakka_writing(dir: &Path) -> Value {
    sakka_writing_with(dir, crate::hold::pid_alive)
}

fn sakka_writing_with(dir: &Path, alive: impl Fn(u32) -> bool) -> Value {
    let Ok(text) = std::fs::read_to_string(dir.join(SAKKA_WRITING_FILE)) else {
        return Value::Null;
    };
    let Ok(v) = serde_json::from_str::<Value>(&text) else {
        return Value::Null;
    };
    let Some(pid) = v
        .get("pid")
        .and_then(Value::as_u64)
        .and_then(|p| u32::try_from(p).ok())
    else {
        return Value::Null;
    };
    if !alive(pid) {
        return Value::Null;
    }
    json!({
        "command": s(&v, "command"),
        "started_at": s(&v, "started_at"),
        "pid": pid,
    })
}

/// `daihon status --json` の先行調査のうち、`decision` が `null` でないものを、自分待ちの判断にする。
/// `decision` を答えない古い daihon（キーが無い先行調査がある）なら `None`。
fn spike_decisions(st: &Value, cd: &str) -> Option<Vec<Value>> {
    if !arr(st, "spikes").all(|sp| sp.get("decision").is_some()) {
        return None;
    }
    let mut out = Vec::new();
    for sp in arr(st, "spikes") {
        let Some(what) = spike_decision_label(s(sp, "decision")) else {
            continue;
        };
        let id = s(sp, "id");
        out.push(waiting(
            "decision",
            format!("spike:{id}"),
            format!("先行調査 {id} が{what} — {}", s(sp, "question")),
            format!("{cd}sakka consult --spike {id}"),
        ));
    }
    Some(out)
}

/// `daihon status --json` の先行調査の `decision` の言葉。判断に出さないもの（`null` など）は `None`。
fn spike_decision_label(decision: &str) -> Option<&'static str> {
    match decision {
        "no_go" => Some("不可"),
        "conditional" => Some("条件つき可"),
        "overdue" => Some("期限切れ"),
        _ => None,
    }
}

fn waiting(kind: &str, id: String, summary: String, next: String) -> Value {
    json!({ "kind": kind, "id": id, "summary": summary, "next": next })
}

/// 1 つのプロジェクトの様子。`home` は登録の置き場（入口の控えを読む）。
pub fn collect(p: &Project, home: &Path, now_unix: i64) -> Value {
    let mut errors: Vec<String> = Vec::new();
    let dir = p.path.as_path();
    let cd = format!("cd {} && ", sh_quote(&p.path.to_string_lossy()));
    let page = format!(
        "daihon view --workdir {} --serve",
        sh_quote(&p.path.to_string_lossy())
    );

    let mut progress = Map::new();
    let mut approvals = Vec::new();
    let mut manuals = Vec::new();
    let mut decisions = Vec::new();
    let mut questions = Vec::new();
    // daihon status --json の先行調査が `decision` を答えたか（答えたら、条件つき可は判断に出す）
    let mut spike_decisions_known = false;
    let mut changes: Vec<String> = Vec::new();
    let mut fix_queue: Option<Vec<String>> = None;
    // 頼んで足した行・変えた行のシナリオ（問答の id と、その問答に質問が残っているか）
    let mut touched: Vec<Touched> = Vec::new();

    if !dir.is_dir() {
        errors.push(format!(
            "場所 {} がフォルダとして見つかりません",
            p.path.display()
        ));
        return project_json(
            p,
            Value::Object(progress),
            Vec::new(),
            changes,
            Vec::new(),
            page,
            errors,
        );
    }
    let mut r = Runner {
        dir,
        missing: Vec::new(),
    };

    // daihon: シナリオの状態ごとの数、承認されていないペルソナ、未仕分けの詰まり
    match r.json("daihon", &["status", "--json"]) {
        Ok(None) => {}
        Ok(Some(st)) => {
            let mut by_status = Map::new();
            let mut total = 0u64;
            for sc in arr(&st, "scenarios") {
                total += 1;
                let k = s(sc, "status");
                let k = if k.is_empty() { "unknown" } else { k };
                let n = by_status.get(k).and_then(Value::as_u64).unwrap_or(0) + 1;
                by_status.insert(k.to_string(), json!(n));
            }
            progress.insert("scenarios".into(), json!(total));
            progress.insert("by_status".into(), Value::Object(by_status));
            for per in arr(&st, "personas") {
                let state = s(per, "approval");
                if state == "approved" {
                    continue;
                }
                let id = s(per, "id");
                let why = match state {
                    "changed" => "承認のあとで中身が変わった",
                    "" | "unapproved" | "pending" | "none" | "new" => "まだ承認していない",
                    other => other,
                };
                approvals.push(waiting(
                    "approval",
                    id.to_string(),
                    format!("ペルソナ「{}」の承認（{why}）", s(per, "name")),
                    format!("{cd}daihon approve persona {id}  # 自分の端末で打つ（エージェントからは記録できない）"),
                ));
            }
            for f in arr(&st, "untriaged").filter(|f| s(f, "kind") == "stuck") {
                let id = s(f, "id");
                let scen = s(f, "scenario");
                let summary = if scen.is_empty() {
                    s(f, "summary").to_string()
                } else {
                    format!("{scen}: {}", s(f, "summary"))
                };
                decisions.push(waiting(
                    "decision",
                    id.to_string(),
                    format!("詰まりの判断 — {summary}"),
                    format!("{cd}sakka consult --finding {id}"),
                ));
            }
            // 判断のカードになる先行調査（不可・条件つき可・期限切れ）。どれを出すかは daihon が
            // `decision` で答える（ページのカードと同じ決め方）。入口は読むだけで、自分では決めない。
            if let Some(sp) = spike_decisions(&st, &cd) {
                spike_decisions_known = true;
                decisions.extend(sp);
            }
        }
        Err(e) => errors.push(e),
    }

    // kantoku: 人の確認、修正ループの順番待ち、見張りの状態
    let manual_next = format!("{page}  # ページのボタンで記録する（一覧は {cd}kantoku manual）");
    match r.json("kantoku", &["manual", "--json"]) {
        Ok(None) => {}
        Ok(Some(m)) => {
            for g in arr(&m, "groups") {
                let scen = s(g, "scenario");
                for it in arr(g, "items") {
                    let check = s(it, "check");
                    let what = [s(it, "operation"), s(it, "expect")]
                        .iter()
                        .filter(|x| !x.is_empty())
                        .cloned()
                        .collect::<Vec<_>>()
                        .join(" → ");
                    manuals.push(waiting(
                        "manual",
                        format!("{scen}/{check}"),
                        format!("{scen} {check}: {what}"),
                        manual_next.clone(),
                    ));
                }
                for gap in arr(g, "virtual_gaps") {
                    let fid = s(gap, "finding");
                    manuals.push(waiting(
                        "manual",
                        format!("{scen}/gap:{fid}"),
                        format!(
                            "{scen}: 仮想では通ったが実機と食い違う（{}）— {}",
                            s(gap, "real_check"),
                            s(gap, "summary")
                        ),
                        manual_next.clone(),
                    ));
                }
            }
            // 条件つき可の先行調査は、daihon が `decision` を答えるなら「判断」に出したので、ここには出さない
            // （同じものを 2 回並べない）。`decision` を答えない古い daihon のときだけ、今までどおりここに出す。
            for sp in arr(&m, "spikes").filter(|_| !spike_decisions_known) {
                let id = s(sp, "spike");
                manuals.push(waiting(
                    "manual",
                    format!("spike:{id}"),
                    format!("先行調査 {id} の見極め: {}", s(sp, "question")),
                    manual_next.clone(),
                ));
            }
        }
        Err(e) => errors.push(e),
    }
    match r.json("kantoku", &["fix", "--queue", "--json"]) {
        Ok(None) => {}
        Ok(Some(q)) => {
            let items: Vec<Value> = arr(&q, "queue").map(queue_item).collect();
            fix_queue = Some(
                items
                    .iter()
                    .map(|it| s(it, "scenario").to_string())
                    .collect(),
            );
            progress.insert("fix_queue".into(), Value::Array(items));
        }
        Err(e) => errors.push(e),
    }
    match r.json("kantoku", &["status", "--json"]) {
        Ok(None) => {}
        Ok(Some(w)) => {
            let watches = w
                .pointer("/periodic/watches")
                .and_then(Value::as_array)
                .map(Vec::len)
                .unwrap_or(0);
            progress.insert(
                "watch".into(),
                json!({
                    "initialized": w.get("initialized").cloned().unwrap_or(Value::Null),
                    "daemon_pid": w.get("daemon_pid").cloned().unwrap_or(Value::Null),
                    "running_now": w.get("running_now").cloned().unwrap_or(Value::Null),
                    "periodic": w.pointer("/periodic/registered").cloned().unwrap_or(Value::Null),
                    "periodic_watches": watches,
                }),
            );
        }
        Err(e) => errors.push(e),
    }

    // sakka: 残っている質問と、直近の問答の差分の行
    match r.json("sakka", &["sessions", "--json"]) {
        Ok(None) => {}
        Ok(Some(ss)) => {
            let since = now_unix - CHANGES_DAYS * 24 * 3600;
            for se in arr(&ss, "sessions") {
                let sid = s(se, "session");
                // gekidan cancel で取り消した問答は、自分待ちの質問にも、順番待ちに入れられる行にも出さない
                if crate::cancel::is_cancelled(home, &p.name, sid) {
                    continue;
                }
                let open_questions = arr(se, "questions").next().is_some();
                for q in arr(se, "questions") {
                    let qid = s(q, "id");
                    let mut summary = s(q, "question").to_string();
                    if !s(q, "recommend").is_empty() {
                        summary.push_str(&format!("（推し: {}）", s(q, "recommend")));
                    }
                    questions.push(waiting(
                        "question",
                        format!("{sid}/{qid}"),
                        summary,
                        format!("{cd}sakka answer --session {sid} <答えのファイル>  # answers に id \"{qid}\" の答えを書く"),
                    ));
                }
                let recent = timeutil::parse_rfc3339(s(se, "at"))
                    .map(|t| t >= since)
                    .unwrap_or(true);
                if recent {
                    // 入口で頼んだ問答は、入口の控えにある全部の回の差分を先に出す
                    // （sakka の changes は最後の回の分だけになる）。入口を通らない問答は控えが無く、今までどおり。
                    let kept = crate::ledger::load(home, &p.name, sid);
                    let latest = arr(se, "changes").filter_map(Value::as_str);
                    let mine: Vec<String> = kept
                        .iter()
                        .map(String::as_str)
                        .chain(latest)
                        .map(str::to_string)
                        .collect();
                    for c in &mine {
                        if !changes.iter().any(|x| x == c) {
                            changes.push(c.clone());
                        }
                    }
                    for id in crate::ask::scenario_ids(&mine) {
                        touched.push(Touched {
                            scenario: id,
                            session: sid.to_string(),
                            open_questions,
                        });
                    }
                }
            }
        }
        Err(e) => errors.push(e),
    }

    // いま順番待ちに入れられる行（入れるかどうかは kantoku の確かめる口で決め、入口は入れない）
    let enqueue_ready = if r.missing.iter().any(|m| m == "kantoku") {
        Vec::new()
    } else {
        ready_rows(dir, &touched, fix_queue.as_deref(), &mut errors)
    };

    let mut all = approvals;
    all.extend(manuals);
    all.extend(decisions);
    all.extend(questions);
    project_json(
        p,
        Value::Object(progress),
        all,
        changes,
        enqueue_ready,
        page,
        errors,
    )
}

/// 頼んで足した・変えたシナリオ 1 つ（どの問答で、その問答に質問が残っているか）。
struct Touched {
    scenario: String,
    session: String,
    open_questions: bool,
}

/// 入れるコマンド（人か秘書が打つ）。
pub fn enqueue_command(scenario: &str, root: &Path) -> String {
    format!(
        "kantoku fix --enqueue {} --root {}",
        sh_quote(scenario),
        sh_quote(&root.to_string_lossy())
    )
}

/// 候補を絞る（確かめる口を呼ぶ前）: 質問が残っている問答が足した・変えたシナリオと、
/// 順番待ちにもう入っているシナリオを外す。同じシナリオは 1 回だけ（最初に見つけた問答）。
fn candidates(touched: &[Touched], queued: &[String]) -> Vec<(String, String)> {
    let mut out: Vec<(String, String)> = Vec::new();
    for t in touched {
        if out.iter().any(|(id, _)| *id == t.scenario) {
            continue;
        }
        let blocked = touched
            .iter()
            .any(|u| u.scenario == t.scenario && u.open_questions);
        if blocked || queued.contains(&t.scenario) {
            continue;
        }
        out.push((t.scenario.clone(), t.session.clone()));
    }
    out
}

/// 候補ごとに `kantoku fix --enqueue <シナリオ> --check --json` を呼び、`would_add` のものだけを返す。
/// 断り（`refused`）は終了コードが 0 でないが、出ないだけで、読めなかったものには数えない。
fn ready_rows(
    dir: &Path,
    touched: &[Touched],
    queue: Option<&[String]>,
    errors: &mut Vec<String>,
) -> Vec<Value> {
    // 順番待ちが読めなかったときは、入っているかどうか分からないので出さない
    let Some(queued) = queue else {
        return Vec::new();
    };
    let root = dir.to_string_lossy().into_owned();
    let mut out = Vec::new();
    for (id, session) in candidates(touched, queued) {
        let args = [
            "fix",
            "--enqueue",
            id.as_str(),
            "--check",
            "--json",
            "--root",
            root.as_str(),
        ];
        match check_json(dir, "kantoku", &args) {
            Ok(v) if s(&v, "outcome") == "would_add" => out.push(json!({
                "scenario": id,
                "session": session,
                "next": enqueue_command(&id, dir),
            })),
            Ok(_) => {}
            Err(e) => errors.push(e),
        }
    }
    out
}

/// 道具を 1 回呼んで、終了コードによらず標準出力の JSON を読む（断りも JSON で答える口のため）。
fn check_json(dir: &Path, tool: &str, args: &[&str]) -> Result<Value, String> {
    let shown = format!("{tool} {}", args.join(" "));
    let out = Command::new(tool)
        .args(args)
        .current_dir(dir)
        .stdin(Stdio::null())
        .stdout(Stdio::piped())
        .stderr(Stdio::piped())
        .output()
        .map_err(|e| format!("{shown} を起動できません: {e}"))?;
    serde_json::from_slice(&out.stdout).map_err(|_| {
        let err = String::from_utf8_lossy(&out.stderr);
        let first = err
            .lines()
            .map(str::trim)
            .find(|l| !l.is_empty())
            .unwrap_or("");
        format!(
            "{shown} の出力が JSON として読めません（終了コード {}）: {}",
            out.status
                .code()
                .map(|c| c.to_string())
                .unwrap_or_else(|| "（シグナル）".into()),
            one_line(first, 200)
        )
    })
}

fn queue_item(q: &Value) -> Value {
    let checks: Vec<String> = arr(q, "checks")
        .map(|c| format!("{}: {}", s(c, "id"), s(c, "reason")))
        .collect();
    let reason = match q.get("returned").filter(|r| r.is_object()) {
        Some(r) => format!(
            "Sakka の仕分けで戻った（発見 {}）: {}",
            s(r, "finding"),
            s(r, "note")
        ),
        None => format!("修正ループの前から落ちていた（{}）", checks.join("・")),
    };
    json!({
        "scenario": s(q, "scenario"),
        "summary": s(q, "summary"),
        "at": s(q, "at"),
        "reason": reason,
        "checks": arr(q, "checks").cloned().collect::<Vec<_>>(),
    })
}

fn project_json(
    p: &Project,
    progress: Value,
    waiting: Vec<Value>,
    changes: Vec<String>,
    enqueue_ready: Vec<Value>,
    page: String,
    errors: Vec<String>,
) -> Value {
    json!({
        "name": p.name,
        "path": p.path.to_string_lossy(),
        "sakka_writing": sakka_writing(&p.path),
        "progress": progress,
        "waiting": waiting,
        "changes": changes,
        "enqueue_ready": enqueue_ready,
        "page": page,
        "error": if errors.is_empty() { Value::Null } else { Value::String(errors.join("; ")) },
    })
}

const KIND_JA: &[(&str, &str)] = &[
    ("approval", "承認"),
    ("manual", "人の確認"),
    ("decision", "判断"),
    ("question", "質問"),
];

/// 人が読む形（1 画面）。
pub fn render(projects: &[Value]) -> String {
    let mut o = String::new();
    if projects.is_empty() {
        o.push_str("登録したプロジェクトがありません。gekidan project add <パス> --name <名前> で登録してください。\n");
        return o;
    }
    for (i, p) in projects.iter().enumerate() {
        if i > 0 {
            o.push('\n');
        }
        o.push_str(&format!("■ {}  {}\n", s(p, "name"), s(p, "path")));
        if s(p, "enqueue_mode") == "review" {
            let how = if s(p, "enqueue_source") == "project" {
                format!(
                    "プロジェクトの設定（enqueue: review）。すぐ入れるように戻すには: gekidan project set {} --enqueue now",
                    sh_quote(s(p, "name"))
                )
            } else {
                format!(
                    "全体の設定（config.json の enqueue: review）。このプロジェクトだけすぐ入れるには: gekidan project set {} --enqueue now",
                    sh_quote(s(p, "name"))
                )
            };
            o.push_str(&format!(
                "  入口は順番待ちに入れません（入れるのは kantoku fix --enqueue <行> を打ったときだけ）: {how}\n"
            ));
        }
        if let Some(w) = p.get("sakka_writing").filter(|w| w.is_object()) {
            let or_unknown = |k: &str| {
                let v = s(w, k);
                if v.is_empty() {
                    "不明".to_string()
                } else {
                    v.to_string()
                }
            };
            o.push_str(&format!(
                "  Sakka が台本を書いている（command {}、started_at {}、pid {}）。書き終わるまで、デーモンは次の修正ループを始めない\n",
                or_unknown("command"),
                or_unknown("started_at"),
                w.get("pid").cloned().unwrap_or(Value::Null)
            ));
        }
        let pr = &p["progress"];
        if let Some(by) = pr.get("by_status").and_then(Value::as_object) {
            let parts: Vec<String> = by.iter().map(|(k, v)| format!("{k} {}", v)).collect();
            let n = pr.get("scenarios").cloned().unwrap_or(json!(0));
            if parts.is_empty() {
                o.push_str(&format!("  進み: シナリオ {n} 本\n"));
            } else {
                o.push_str(&format!(
                    "  進み: シナリオ {n} 本（{}）\n",
                    parts.join("・")
                ));
            }
        }
        if let Some(q) = pr.get("fix_queue").and_then(Value::as_array) {
            if q.is_empty() {
                o.push_str("  修正ループの順番待ち: なし\n");
            } else {
                o.push_str(&format!("  修正ループの順番待ち（{} 件）:\n", q.len()));
                for (n, it) in q.iter().enumerate() {
                    o.push_str(&format!(
                        "    {}. {} — {}\n       入った理由: {}\n",
                        n + 1,
                        s(it, "scenario"),
                        s(it, "summary"),
                        s(it, "reason")
                    ));
                }
            }
        }
        if let Some(h) = pr.get("held").and_then(Value::as_array) {
            if !h.is_empty() {
                o.push_str(&format!(
                    "  預かっている頼み（{} 件。デーモンが回し終わったら、待つ役が Sakka に書かせる）:\n",
                    h.len()
                ));
                for it in h {
                    o.push_str(&format!(
                        "    {} {} — {}\n",
                        s(it, "id"),
                        s(it, "at"),
                        s(it, "summary")
                    ));
                    if let Some(e) = it.get("error").and_then(Value::as_str) {
                        o.push_str(&format!("       書けなかった（もう書かせない）: {e}\n"));
                    }
                }
            }
        }
        if let Some(w) = pr.get("enqueue_waiting").and_then(Value::as_array) {
            if !w.is_empty() {
                let waiter = match pr.get("enqueue_waiter").and_then(Value::as_u64) {
                    Some(pid) => format!("待つ役 pid {pid}"),
                    None => "待つ役はいない。次の gekidan status で起こし直す".to_string(),
                };
                o.push_str(&format!(
                    "  入口の待つ役が待っている行（{} 件。{waiter}。承認は人が自分の端末で打つ）:\n",
                    w.len()
                ));
                for it in w {
                    o.push_str(&format!(
                        "    {}（問答 {}）— 入れられるようになったら入口が入れる（{} まで待つ）\n",
                        s(it, "scenario"),
                        s(it, "session"),
                        s(it, "until")
                    ));
                }
            }
        }
        if let Some(a) = pr.get("auto_enqueued").and_then(Value::as_array) {
            if !a.is_empty() {
                o.push_str(&format!(
                    "  入口の待つ役が順番待ちに入れた行（直近 7 日。{} 件。入った理由: 作る）:\n",
                    a.len()
                ));
                for it in a {
                    o.push_str(&format!(
                        "    {}（問答 {}）— 入口が入れた（{}）\n",
                        s(it, "scenario"),
                        s(it, "session"),
                        s(it, "at")
                    ));
                }
            }
        }
        if let Some(c) = pr.get("cancelled").and_then(Value::as_array) {
            if !c.is_empty() {
                o.push_str(&format!(
                    "  取り消した問答（直近 7 日。{} 件。Sakka が書いた行は台本に残っている）:\n",
                    c.len()
                ));
                for it in c {
                    let scen: Vec<&str> = it
                        .get("scenarios")
                        .and_then(Value::as_array)
                        .map(|a| a.iter().filter_map(Value::as_str).collect())
                        .unwrap_or_default();
                    let scen = if scen.is_empty() {
                        "（行なし）".to_string()
                    } else {
                        scen.join(", ")
                    };
                    o.push_str(&format!(
                        "    取り消した: {scen}（問答 {}、{}）\n",
                        s(it, "session"),
                        s(it, "at")
                    ));
                }
            }
        }
        if let Some(w) = pr.get("watch").filter(|w| w.is_object()) {
            let daemon = match w.get("daemon_pid").and_then(Value::as_u64) {
                Some(pid) => format!("動いている（pid {pid}）"),
                None => "止まっている".into(),
            };
            let now = if w.get("running_now").is_some_and(|v| !v.is_null()) {
                "走っている"
            } else {
                "なし"
            };
            let periodic = if w.get("periodic").and_then(Value::as_bool).unwrap_or(false) {
                format!(
                    "登録あり（{} 件）",
                    w.get("periodic_watches").cloned().unwrap_or(json!(0))
                )
            } else {
                "未登録".into()
            };
            o.push_str(&format!(
                "  見張り: デーモン {daemon}・いまの見張り {now}・定期の見張り {periodic}\n"
            ));
        }
        let waiting: Vec<&Value> = p
            .get("waiting")
            .and_then(Value::as_array)
            .map(|a| a.iter().collect())
            .unwrap_or_default();
        if waiting.is_empty() {
            o.push_str("  自分待ち: なし\n");
        } else {
            o.push_str(&format!("  自分待ち（{} 件）:\n", waiting.len()));
            for w in waiting {
                let k = s(w, "kind");
                let ja = KIND_JA
                    .iter()
                    .find(|(e, _)| *e == k)
                    .map(|(_, j)| *j)
                    .unwrap_or(k);
                o.push_str(&format!(
                    "    [{ja}] {}\n       次: {}\n",
                    s(w, "summary"),
                    s(w, "next")
                ));
            }
        }
        if let Some(ready) = p.get("enqueue_ready").and_then(Value::as_array) {
            if ready.is_empty() {
                o.push_str("  順番待ちに入れられる行: なし\n");
            } else {
                o.push_str(&format!(
                    "  順番待ちに入れられる行（{} 件。入口は入れない。読んで、人か秘書が「入れる」のコマンドを打つ）:\n",
                    ready.len()
                ));
                for it in ready {
                    o.push_str(&format!(
                        "    {}（問答 {}）\n       入れる: {}\n",
                        s(it, "scenario"),
                        s(it, "session"),
                        s(it, "next")
                    ));
                }
            }
        }
        let proxy: Vec<&Value> = p
            .get("proxy_answers")
            .and_then(Value::as_array)
            .map(|a| a.iter().collect())
            .unwrap_or_default();
        if !proxy.is_empty() {
            let days = p
                .get("proxy_answer_days")
                .and_then(Value::as_i64)
                .unwrap_or(7);
            o.push_str(&format!(
                "  代理が答えた質問（直近 {days} 日。{} 件。読んで、直したいものは「直す」のコマンドで頼む）:\n",
                proxy.len()
            ));
            for a in proxy {
                let who = match a.get("agent").and_then(Value::as_str) {
                    Some(m) => format!("代理（目印 {m}）"),
                    None => "代理（目印なし）".into(),
                };
                o.push_str(&format!(
                    "    {} → {}  [{who}・{}]\n       直す: {}\n",
                    s(a, "summary"),
                    s(a, "answer"),
                    s(a, "at"),
                    s(a, "next")
                ));
            }
        }
        let changes: Vec<&str> = p
            .get("changes")
            .and_then(Value::as_array)
            .map(|a| a.iter().filter_map(Value::as_str).collect())
            .unwrap_or_default();
        if !changes.is_empty() {
            o.push_str(&format!(
                "  頼んで足した行・変えた行（直近 {CHANGES_DAYS} 日）:\n"
            ));
            for c in changes {
                o.push_str(&format!("    {c}\n"));
            }
        }
        o.push_str(&format!("  ページ: {}\n", s(p, "page")));
        if let Some(e) = p.get("error").and_then(Value::as_str) {
            o.push_str(&format!("  読めなかったもの: {e}\n"));
        }
    }
    o
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn quoting_keeps_plain_paths_and_quotes_spaces() {
        assert_eq!(sh_quote("/tmp/a"), "/tmp/a");
        assert_eq!(sh_quote("/tmp/a b"), "'/tmp/a b'");
        assert_eq!(sh_quote("it's"), r"'it'\''s'");
    }

    #[test]
    fn a_missing_folder_gives_an_error_and_the_rest() {
        let p = Project {
            name: "x".into(),
            path: "/nonexistent/gekidan-test".into(),
        };
        let v = collect(&p, Path::new("/nonexistent/gekidan-home"), 0);
        assert!(v["error"].as_str().unwrap().contains("見つかりません"));
        assert!(v["page"].as_str().unwrap().contains("daihon view"));
    }

    #[test]
    fn spikes_with_a_decision_become_decisions_with_consult() {
        let st = json!({"spikes": [
            {"id": "a", "question": "Q1", "decision": "no_go"},
            {"id": "b", "question": "Q2", "decision": "conditional"},
            {"id": "c", "question": "Q3", "decision": "overdue"},
            {"id": "d", "question": "Q4", "decision": null},
        ]});
        let v = spike_decisions(&st, "cd /p && ").unwrap();
        let ids: Vec<&str> = v.iter().map(|w| s(w, "id")).collect();
        assert_eq!(ids, ["spike:a", "spike:b", "spike:c"]);
        assert!(v.iter().all(|w| s(w, "kind") == "decision"));
        for (w, (id, what, q)) in v.iter().zip([
            ("a", "不可", "Q1"),
            ("b", "条件つき可", "Q2"),
            ("c", "期限切れ", "Q3"),
        ]) {
            let sum = s(w, "summary");
            assert!(
                sum.contains(id) && sum.contains(what) && sum.contains(q),
                "{sum}"
            );
            assert_eq!(s(w, "next"), format!("cd /p && sakka consult --spike {id}"));
        }
        // decision を答えない古い daihon なら None（人の確認の側に今までどおり出す）
        assert!(spike_decisions(&json!({"spikes": [{"id": "a", "question": "Q"}]}), "").is_none());
    }

    fn t(scenario: &str, session: &str, open: bool) -> Touched {
        Touched {
            scenario: scenario.into(),
            session: session.into(),
            open_questions: open,
        }
    }

    #[test]
    fn candidates_skip_open_questions_and_queued_rows() {
        let touched = vec![
            t("a", "s1", false),
            t("b", "s2", true),
            t("c", "s3", false),
            t("c", "s4", true),
            t("d", "s5", false),
            t("a", "s6", false),
        ];
        let got = candidates(&touched, &["d".to_string()]);
        assert_eq!(got, vec![("a".to_string(), "s1".to_string())]);
    }

    #[test]
    fn the_enqueue_command_quotes_the_folder() {
        assert_eq!(
            enqueue_command("session-rename", Path::new("/tmp/a b")),
            "kantoku fix --enqueue session-rename --root '/tmp/a b'"
        );
    }

    #[test]
    fn ready_rows_are_rendered_apart_from_waiting() {
        let v = json!([{
            "name": "app", "path": "/tmp/app", "progress": {}, "waiting": [], "changes": [],
            "enqueue_ready": [{"scenario": "x", "session": "s1", "next": "kantoku fix --enqueue x --root /tmp/app"}],
            "page": "p", "error": null
        }]);
        let out = render(v.as_array().unwrap());
        assert!(out.contains("順番待ちに入れられる行（1 件"), "{out}");
        assert!(
            out.contains("kantoku fix --enqueue x --root /tmp/app"),
            "{out}"
        );
        assert!(out.contains("自分待ち: なし"), "{out}");
    }

    fn tmp_dir(tag: &str) -> std::path::PathBuf {
        let d = std::env::temp_dir().join(format!(
            "gekidan-sakka-writing-{tag}-{}",
            std::process::id()
        ));
        let _ = std::fs::remove_dir_all(&d);
        std::fs::create_dir_all(d.join(".kantoku")).unwrap();
        d
    }

    #[test]
    fn a_live_sakka_mark_is_shown_and_left_untouched() {
        let d = tmp_dir("live");
        let body = r#"{"pid":4242,"command":"brief","started_at":"2026-12-09T10:00:00+09:00"}"#;
        std::fs::write(d.join(SAKKA_WRITING_FILE), body).unwrap();
        let w = sakka_writing_with(&d, |p| p == 4242);
        assert_eq!(w["command"], "brief");
        assert!(w["started_at"].as_str().unwrap().contains("10:00"));
        assert_eq!(
            std::fs::read_to_string(d.join(SAKKA_WRITING_FILE)).unwrap(),
            body
        );
        let v = json!([{
            "name": "app", "path": "/tmp/app", "sakka_writing": w, "progress": {}, "waiting": [],
            "changes": [], "enqueue_ready": [], "page": "p", "error": null
        }]);
        let out = render(v.as_array().unwrap());
        let lines: Vec<&str> = out
            .lines()
            .filter(|l| l.contains("Sakka が台本を書いている"))
            .collect();
        assert_eq!(lines.len(), 1, "{out}");
        assert!(lines[0].contains("brief"), "{out}");
        let _ = std::fs::remove_dir_all(&d);
    }

    #[test]
    fn missing_broken_or_stale_sakka_marks_are_null() {
        let d = tmp_dir("stale");
        assert!(sakka_writing_with(&d, |_| true).is_null());
        std::fs::write(d.join(SAKKA_WRITING_FILE), "{not json").unwrap();
        assert!(sakka_writing_with(&d, |_| true).is_null());
        std::fs::write(
            d.join(SAKKA_WRITING_FILE),
            r#"{"pid":4242,"command":"answer","started_at":"x"}"#,
        )
        .unwrap();
        assert!(sakka_writing_with(&d, |_| false).is_null());
        assert!(d.join(SAKKA_WRITING_FILE).exists());
        let v = json!([{
            "name": "app", "path": "/tmp/app", "sakka_writing": null, "progress": {}, "waiting": [],
            "changes": [], "enqueue_ready": [], "page": "p", "error": null
        }]);
        assert!(!render(v.as_array().unwrap()).contains("Sakka が台本を書いている"));
        let _ = std::fs::remove_dir_all(&d);
    }

    #[test]
    fn queue_items_carry_a_reason() {
        let q = json!({"scenario":"a","summary":"s","at":"2026-12-06T00:00:00Z","checks":[{"id":"s1-c1","reason":"落ちた"}]});
        let v = queue_item(&q);
        assert!(v["reason"].as_str().unwrap().contains("s1-c1: 落ちた"));
    }
}
