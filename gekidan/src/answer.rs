//! `gekidan answer <プロジェクトの名前> ...`: `gekidan ask` で返ってきた質問に答える。
//!
//! - `--id <質問の id> --yes|--no|--text <文> [--by owner|proxy]` で 1 つの質問に答える（`--by` を省くと本人）。
//!   `--text -`（`--text=-`）なら、答えの文を標準入力から読む（末尾の改行だけを除き、シェルに通さずそのまま渡す）。
//! - `<答えのファイル>`（sakka-answer の `answers` の配列）をそのまま渡して、いくつもの質問にまとめて答える。
//! - `--session` を省くと、`sakka sessions --json` で残っている質問にその id を持つ問答を使う
//!   （当たる問答が 2 つ以上なら、問答の id を出して断る）。
//! - 答えを `sakka answer --session <問答の id> --json` に渡し、質問も承認待ちのペルソナも残らなければ、
//!   その問答で足した・変えたシナリオ（前の回の差分を含む）を `gekidan ask` と同じ条件で順番待ちに入れる。
//! - `sakka answer` が 75（デーモンが回している）で断ったら、答えを預かり、空いたときに待つ役が書かせる。
//!
//! 知らない質問の id・問答・プロジェクト、形の合わない答えは、Sakka のエージェントを起動せず、何も書き換えずに断る。
//! 中から呼ばれた印 `GEKIDAN_INSIDE_RUN` があるときは、どの質問かを調べる前に、`sakka` も `kantoku` も呼ばずに断る。
//! 目印 `DAIHON_AGENT`（空でない値）だけのとき（秘書など、外から呼ぶエージェント）は受け付け、答えを
//! 目印の値つきの代理の答え（`proxy`）として Sakka に渡す（`--by` を省いても `--by proxy` でも）。
//! 目印があるのに `--by owner` を付けたとき、答えのファイルに `by` が `owner` の答えがあるときは、
//! `sakka` も `kantoku` も呼ばずに断る（目印のある呼び手は本人の答えを渡せない）。
//! 答えるたびに、登録の置き場に答えの記録（`answered`）を残す。台本のファイルは自分では読み書きしない。

use crate::answered;
use crate::ask::{self, EnqueuePolicy, Refusal, TempFile, Tools, AGENT_MARK_ENV, INSIDE_RUN_ENV};
use crate::hold::{self, Held};
use crate::ledger;
use crate::registry::{self, Project};
use crate::timeutil;
use serde_json::{json, Value};
use std::fs;
use std::path::{Path, PathBuf};

pub const ANSWER_HELP: &str = "\
使い方:
  gekidan answer <プロジェクトの名前> --id <質問の id> --yes|--no|--text <文> [--by owner|proxy] [--session <問答の id>] [--json]
  gekidan answer <プロジェクトの名前> <答えのファイル> [--session <問答の id>] [--json]

gekidan ask で返ってきた質問に答える。Sakka（sakka answer）が前の問答を踏まえて台本の続きを書く。
  --yes / --no / --text <文>   答え（どれか 1 つ）。--text は「その他」の答えとして文を渡す
  --text -（--text=- も同じ）  答えの文を標準入力から読む。末尾の改行だけを除き、途中の改行や記号・引用符・
                               バッククォートはそのまま答えになる（シェルに通さない）。標準入力が空のときは断る。
                               引用符つきのヒアドキュメントで渡すと、文の中の記号を気にしなくてよい:
                                 gekidan answer app --id q1 --text - <<'EOF'
                                 名前は 40 文字までにする（$ や ` や \"…\" もそのまま）
                                 EOF
  --by owner|proxy             本人の答えか、代理の答えか（省くと owner＝本人。DAIHON_AGENT があるときは proxy）
  --session <問答の id>        省くと、残っている質問にその id を持つ問答を使う（2 つ以上当たれば断る）
答えのファイルは sakka answer と同じ JSON（answers の配列に id・answer（yes・no・other）・text・by）で、
いくつもの質問にまとめて答えられる。
質問が残らず、承認が要るペルソナも無ければ、その問答で足した・変えたシナリオ（前の回の差分を含む）を
kantoku fix --enqueue で順番待ちに入れる（<登録の置き場>/config.json の \"enqueue\" が \"review\" なら入れない）。
デーモンが修正ループを回しているあいだ（sakka answer が 75 で断ったとき）は、答えを預かり、回し終わったら待つ役が書かせる。
環境に GEKIDAN_INSIDE_RUN（修正ループや Sakka の実行の中から呼ばれた印）があるときは断る。
DAIHON_AGENT（エージェントの目印）だけのとき（秘書など、外から呼ぶエージェント）は受け付け、
--by の指定によらず、目印の値つきの代理の答え（proxy）として記録する。--by owner や、答えのファイルの
by が owner の答えは断る（目印のある呼び手は本人の答えを渡せない）。
代理の答えは gekidan status の「代理が答えた質問」（--json では proxy_answers）に出る。
";

/// どう答えるか。
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum Form {
    /// `--id` で 1 つ（`answer` は yes・no・other、`text` は other のときの文、`by` は owner・proxy。
    /// `--by` を省いたときは None で、目印が無ければ owner、あれば proxy になる）。
    One {
        id: String,
        answer: String,
        text: String,
        by: Option<String>,
    },
    /// 答えのファイル。
    File(PathBuf),
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct AnswerArgs {
    pub project: String,
    pub form: Form,
    pub session: Option<String>,
    pub json: bool,
}

const BYS: [&str; 2] = ["owner", "proxy"];
const ANSWERS: [&str; 3] = ["yes", "no", "other"];

fn by_error(by: &str) -> String {
    format!("--by は owner（本人）か proxy（代理）にしてください（いまは「{by}」）")
}

/// `--text -`（`--text=-`）のときの、標準入力の印。
const STDIN_MARK: &str = "-";

/// 標準入力から答えの文を読む（`--text -` のとき）。
fn read_stdin() -> Result<String, String> {
    use std::io::Read;
    let mut s = String::new();
    std::io::stdin()
        .read_to_string(&mut s)
        .map_err(|e| format!("--text - の答えの文が標準入力から読めません: {e}"))?;
    Ok(s)
}

/// 標準入力から読んだ答えの文を整える（末尾の改行だけを除き、途中の改行や記号はそのまま）。
/// 空か、空白と改行だけなら `Err`。
fn stdin_text(raw: &str) -> Result<String, String> {
    let text = raw.trim_end_matches(['\n', '\r']);
    if text.trim().is_empty() {
        return Err(
            "--text - の答えの文が標準入力にありません（標準入力が空か、空白と改行だけです）。\
             答えの文を標準入力で渡してください（例: gekidan answer <プロジェクトの名前> --id <質問の id> --text - <<'EOF'）"
                .into(),
        );
    }
    Ok(text.to_string())
}

/// 引数を読む。`Ok(None)` は使い方の表示。形の合わない答えは `Err`（どの道具も呼ばない）。
/// `--text -` のときは、引数の形を確かめてから標準入力を読む。
pub fn parse_args(args: &[String]) -> Result<Option<AnswerArgs>, String> {
    parse_args_with(args, read_stdin)
}

/// `parse_args` の中身。`stdin` は `--text -` のときだけ、引数の形を確かめたあとに 1 回呼ぶ。
pub fn parse_args_with(
    args: &[String],
    stdin: impl FnOnce() -> Result<String, String>,
) -> Result<Option<AnswerArgs>, String> {
    let mut json = false;
    let mut id: Option<String> = None;
    let mut by: Option<String> = None;
    let mut session: Option<String> = None;
    // 答えの印（--yes・--no・--text）。数えて、ちょうど 1 つかを確かめる
    let mut marks: Vec<(String, String)> = Vec::new();
    let mut pos: Vec<String> = Vec::new();
    let mut i = 0;
    let value = |i: usize, flag: &str| -> Result<String, String> {
        args.get(i + 1)
            .cloned()
            .ok_or_else(|| format!("{flag} のあとに値を書いてください"))
    };
    while i < args.len() {
        let a = args[i].as_str();
        match a {
            "--json" => json = true,
            "-h" | "--help" => return Ok(None),
            "--yes" => marks.push(("yes".into(), String::new())),
            "--no" => marks.push(("no".into(), String::new())),
            "--text" => {
                marks.push(("other".into(), value(i, "--text")?));
                i += 1;
            }
            "--id" => {
                id = Some(value(i, "--id")?);
                i += 1;
            }
            "--by" => {
                by = Some(value(i, "--by")?);
                i += 1;
            }
            "--session" => {
                session = Some(value(i, "--session")?);
                i += 1;
            }
            "--" => {
                pos.extend(args[i + 1..].iter().cloned());
                break;
            }
            _ if a.starts_with("--text=") => {
                marks.push(("other".into(), a["--text=".len()..].to_string()))
            }
            _ if a.starts_with("--id=") => id = Some(a["--id=".len()..].to_string()),
            _ if a.starts_with("--by=") => by = Some(a["--by=".len()..].to_string()),
            _ if a.starts_with("--session=") => session = Some(a["--session=".len()..].to_string()),
            _ if a.starts_with("--") => return Err(format!("知らない引数です: {a}")),
            _ => pos.push(a.to_string()),
        }
        i += 1;
    }
    let mut pos = pos.into_iter();
    let project = pos.next().ok_or(
        "答えるプロジェクトの名前を書いてください（gekidan answer <プロジェクトの名前> --id <質問の id> --yes|--no|--text <文>）",
    )?;
    let file = pos.next();
    if let Some(extra) = pos.next() {
        return Err(format!(
            "答えのファイルは 1 つだけです: {extra}（空白を含む文は --text \"…\" で渡す）"
        ));
    }
    if let Some(s) = &session {
        if s.trim().is_empty() {
            return Err("--session のあとに問答の id を書いてください".into());
        }
    }
    let form = match (file, id) {
        (Some(_), Some(_)) => {
            return Err(
                "答えのファイルと --id は一緒に使えません（1 つなら --id、まとめてならファイル）"
                    .into(),
            )
        }
        (Some(f), None) => {
            if !marks.is_empty() || by.is_some() {
                return Err("答えのファイルを渡すときは、--yes・--no・--text・--by は使えません（ファイルの answers に書く）".into());
            }
            Form::File(PathBuf::from(f))
        }
        (None, None) => {
            return Err(
                "答える質問を --id <質問の id> で書くか、答えのファイルを渡してください".into(),
            )
        }
        (None, Some(id)) => {
            if id.trim().is_empty() {
                return Err("--id のあとに質問の id を書いてください".into());
            }
            if let Some(b) = &by {
                if !BYS.contains(&b.as_str()) {
                    return Err(by_error(b));
                }
            }
            let (answer, mut text) = match marks.as_slice() {
                [] => return Err(format!(
                    "質問 {id} への答えがありません。--yes・--no・--text <文> のどれか 1 つを付けてください"
                )),
                [one] => one.clone(),
                _ => return Err(format!(
                    "答えは 1 つだけにしてください（--yes・--no・--text・--text - が {} つ付いています）",
                    marks.len()
                )),
            };
            // --text -: 答えの文を標準入力から読む（文はシェルに通さず、そのまま渡す）
            if answer == "other" && text == STDIN_MARK {
                text = stdin_text(&stdin()?)?;
            }
            if answer == "other" && text.trim().is_empty() {
                return Err("--text のあとに答えの文を書いてください".into());
            }
            Form::One {
                id,
                answer,
                text,
                by,
            }
        }
    };
    Ok(Some(AnswerArgs {
        project,
        form,
        session,
        json,
    }))
}

/// 答えのファイルの中身を確かめて、答えた質問の id を返す。
pub fn check_answers(v: &Value) -> Result<Vec<String>, String> {
    let arr = v
        .get("answers")
        .and_then(Value::as_array)
        .ok_or("答えのファイルに answers の配列がありません（{\"answers\": [{\"id\": …, \"answer\": \"yes|no|other\", …}]}）")?;
    if arr.is_empty() {
        return Err("答えのファイルの answers が空です".into());
    }
    let mut ids: Vec<String> = Vec::new();
    for (n, a) in arr.iter().enumerate() {
        let n = n + 1;
        let id = a
            .get("id")
            .and_then(Value::as_str)
            .filter(|s| !s.trim().is_empty())
            .ok_or_else(|| format!("answers の {n} 番目に id（質問の id）がありません"))?;
        let answer = a.get("answer").and_then(Value::as_str).unwrap_or("");
        if !ANSWERS.contains(&answer) {
            return Err(format!(
                "answers の {n} 番目（{id}）の answer は yes・no・other のどれかにしてください（いまは「{answer}」）"
            ));
        }
        let text = match a.get("text") {
            None | Some(Value::Null) => "",
            Some(Value::String(t)) => t.as_str(),
            Some(_) => {
                return Err(format!(
                    "answers の {n} 番目（{id}）の text は文字列にしてください"
                ))
            }
        };
        if answer == "other" && text.trim().is_empty() {
            return Err(format!(
                "answers の {n} 番目（{id}）は answer が other なので、text に答えの文を書いてください"
            ));
        }
        match a.get("by") {
            None | Some(Value::Null) => {}
            Some(Value::String(b)) if BYS.contains(&b.as_str()) => {}
            Some(other) => {
                let b = other
                    .as_str()
                    .map(str::to_string)
                    .unwrap_or_else(|| other.to_string());
                return Err(format!("answers の {n} 番目（{id}）の {}", by_error(&b)));
            }
        }
        if ids.iter().any(|x| x == id) {
            return Err(format!("answers に同じ質問の id「{id}」が 2 回あります"));
        }
        ids.push(id.to_string());
    }
    Ok(ids)
}

/// 答えのファイルの中身（`--id` の形なら組み立てる。`--by` を省いたときは `default_by`）。
fn answers_value(form: &Form, default_by: &str) -> Result<Value, String> {
    match form {
        Form::One {
            id,
            answer,
            text,
            by,
        } => {
            let by = by.as_deref().unwrap_or(default_by);
            Ok(json!({ "answers": [{ "id": id, "answer": answer, "text": text, "by": by }] }))
        }
        Form::File(f) => {
            let text = fs::read_to_string(f)
                .map_err(|e| format!("答えのファイル {} が読めません: {e}", f.display()))?;
            serde_json::from_str(&text).map_err(|e| {
                format!(
                    "答えのファイル {} が JSON として読めません: {e}",
                    f.display()
                )
            })
        }
    }
}

/// 答える問答（`sakka sessions --json` の 1 つ）を決める。
pub fn pick_session<'a>(
    sessions: &'a [Value],
    ids: &[String],
    session: Option<&str>,
) -> Result<&'a Value, String> {
    let sid = |se: &Value| {
        se.get("session")
            .and_then(Value::as_str)
            .unwrap_or("")
            .to_string()
    };
    let has = |se: &Value, id: &str| {
        se.get("questions")
            .and_then(Value::as_array)
            .into_iter()
            .flatten()
            .any(|q| q.get("id").and_then(Value::as_str) == Some(id))
    };
    if let Some(want) = session {
        let se = sessions.iter().find(|se| sid(se) == want).ok_or_else(|| {
            format!("問答「{want}」は見つかりません（sakka sessions で一覧が見られます）")
        })?;
        let missing: Vec<&str> = ids
            .iter()
            .filter(|id| !has(se, id))
            .map(String::as_str)
            .collect();
        if !missing.is_empty() {
            return Err(format!(
                "問答 {want} の残っている質問に、id「{}」はありません（答え済みか、知らない質問の id です）",
                missing.join("」「")
            ));
        }
        return Ok(se);
    }
    for id in ids {
        if !sessions.iter().any(|se| has(se, id)) {
            return Err(format!(
                "残っている質問に、id「{id}」を持つ問答がありません（答え済みか、知らない質問の id です。gekidan status で残っている質問が見られます）"
            ));
        }
    }
    let hits: Vec<&Value> = sessions
        .iter()
        .filter(|se| ids.iter().all(|id| has(se, id)))
        .collect();
    match hits.as_slice() {
        [one] => Ok(one),
        [] => Err(format!(
            "質問 {} は 1 つの問答にそろっていません。問答ごとに --session <問答の id> を付けて答えてください",
            ids.join(", ")
        )),
        many => Err(format!(
            "残っている質問に id「{}」を持つ問答が {} つあります（{}）。--session <問答の id> で選んでください",
            ids.join("」「"),
            many.len(),
            many.iter().map(|se| sid(se)).collect::<Vec<_>>().join(", ")
        )),
    }
}

fn strs(v: &Value, key: &str) -> Vec<String> {
    v.get(key)
        .and_then(Value::as_array)
        .into_iter()
        .flatten()
        .filter_map(Value::as_str)
        .map(str::to_string)
        .collect()
}

/// 前の回の差分（`sakka sessions` のその問答の `changes` と、入口の控え）をまとめる。
fn merge(a: Vec<String>, b: Vec<String>) -> Vec<String> {
    let mut out = a;
    for l in b {
        if !out.contains(&l) {
            out.push(l);
        }
    }
    out
}

/// status に出す預かりの 1 行。
fn held_summary(session: &str, answers: &Value, questions: &[Value]) -> String {
    let parts: Vec<String> = answers
        .get("answers")
        .and_then(Value::as_array)
        .into_iter()
        .flatten()
        .map(|a| {
            let id = a.get("id").and_then(Value::as_str).unwrap_or("");
            let q = questions
                .iter()
                .find(|q| q.get("id").and_then(Value::as_str) == Some(id))
                .and_then(|q| q.get("question"))
                .and_then(Value::as_str)
                .unwrap_or("");
            if q.is_empty() {
                id.to_string()
            } else {
                format!("{id}「{q}」")
            }
        })
        .collect();
    format!("答え（問答 {session}）: {}", parts.join("、"))
}

/// 答えを 1 回書かせる（sakka answer → 順番待ち）。75 で断られたら `busy` を入れて返す。
fn write(
    p: &Project,
    session: &str,
    answers: &Value,
    prior: &[String],
    mode: EnqueuePolicy,
    tools: &Tools,
) -> Value {
    let root = p.path.to_string_lossy().into_owned();
    let text = serde_json::to_string_pretty(answers).expect("JSON にできる") + "\n";
    match TempFile::create("answer", "answers.json", &text) {
        Err(e) => ask::write_round(p, mode, tools, "answer", Err(e), prior),
        Ok(f) => {
            let file = f.file.to_string_lossy().into_owned();
            let args = vec![
                "answer".to_string(),
                "--session".into(),
                session.to_string(),
                "--json".into(),
                "--root".into(),
                root,
                file,
            ];
            let mut v = ask::write_round(p, mode, tools, "answer", Ok(args), prior);
            // Sakka が問答の id を返さなかったとき（75 など）でも、どの問答への答えかを残す
            if let Some(o) = v.as_object_mut() {
                if o.get("session")
                    .and_then(Value::as_str)
                    .unwrap_or("")
                    .is_empty()
                {
                    o.insert("session".into(), json!(session));
                }
            }
            v
        }
    }
}

/// 待つ役が、預かった答えを書かせる。
pub(crate) fn write_held(p: &Project, h: &Held, mode: EnqueuePolicy, tools: &Tools) -> Value {
    let session = h.raw.get("session").and_then(Value::as_str).unwrap_or("");
    let answers = h.raw.get("answers").cloned().unwrap_or(json!({}));
    let prior = strs(&Value::Object(h.raw.clone()), "prior_changes");
    write(p, session, &answers, &prior, mode, tools)
}

/// 答えを回す。断るときは `Err`（Sakka のエージェントは起動せず、何も書き換えない）。
pub fn run(
    a: &AnswerArgs,
    mark: Option<&str>,
    home: &Path,
    projects: &[Project],
    tools: &Tools,
) -> Result<Value, Refusal> {
    let mark = mark.map(str::trim).filter(|m| !m.is_empty());
    // 目印のある呼び手は、本人の答えを渡せない（どの道具も呼ばずに断る）
    if let (Some(m), Form::One { by: Some(b), .. }) = (mark, &a.form) {
        if b == "owner" {
            return Err(Refusal(owner_refusal(m, "--by owner が付いている")));
        }
    }
    let Some(p) = projects.iter().find(|p| p.name == a.project) else {
        return Err(Refusal(format!(
            "プロジェクト「{}」は登録されていません（gekidan project list で一覧、gekidan project add <パス> --name {} で登録）",
            a.project, a.project
        )));
    };
    if !p.path.is_dir() {
        return Err(Refusal(format!(
            "プロジェクト「{}」の場所 {} がフォルダとして見つかりません",
            p.name,
            p.path.display()
        )));
    }
    // 取り消した問答には答えない（Sakka を呼ばずに断る）
    if let Some(s) = a.session.as_deref() {
        if crate::cancel::is_cancelled(home, &p.name, s) {
            return Err(Refusal(cancelled_refusal(s)));
        }
    }
    let mut answers =
        answers_value(&a.form, if mark.is_some() { "proxy" } else { "owner" }).map_err(Refusal)?;
    let ids = check_answers(&answers).map_err(Refusal)?;
    if let Some(m) = mark {
        let owners = owner_ids(&answers);
        if !owners.is_empty() {
            return Err(Refusal(owner_refusal(
                m,
                &format!(
                    "答えのファイルに by が owner の答えがある（{}）",
                    owners.join(", ")
                ),
            )));
        }
        // by を書いていない答えも、代理の答えとして渡す
        set_missing_by(&mut answers, "proxy");
    }
    let answered_by = answered_by_value(&answers, mark);
    let mode = ask::resolve_mode(home, &p.name).map_err(Refusal)?;

    // 残っている質問のある問答を読む（読むだけ。エージェントは起動しない）
    let root = p.path.to_string_lossy().into_owned();
    let r = ask::run_tool(
        &p.path,
        &tools.sakka,
        &["sessions", "--json", "--root", &root],
    )
    .map_err(Refusal)?;
    let listed: Value = match serde_json::from_str::<Value>(r.stdout.trim()) {
        Ok(v) if r.code == Some(0) && v.is_object() => v,
        _ => {
            return Err(Refusal(format!(
                "sakka sessions --json（終了コード {}）が読めません: {}",
                ask::code_text(r.code),
                ask::first_line(&r.stderr)
            )))
        }
    };
    let sessions: Vec<Value> = listed
        .get("sessions")
        .and_then(Value::as_array)
        .cloned()
        .unwrap_or_default();
    let se = pick_session(&sessions, &ids, a.session.as_deref()).map_err(Refusal)?;
    let session = se
        .get("session")
        .and_then(Value::as_str)
        .unwrap_or("")
        .to_string();
    if crate::cancel::is_cancelled(home, &p.name, &session) {
        return Err(Refusal(cancelled_refusal(&session)));
    }
    let questions: Vec<Value> = se
        .get("questions")
        .and_then(Value::as_array)
        .cloned()
        .unwrap_or_default();
    // 前の回の差分（sakka answer のあとは、その問答の changes が今回の差分で上書きされるので、先に読む）
    let prior = merge(strs(se, "changes"), ledger::load(home, &p.name, &session));

    let record_answers = |resp: &mut Value| {
        let at = timeutil::rfc3339_utc(timeutil::now_unix());
        let items = answered::entries(&p.name, &session, &answers, &questions, mark, &at);
        if let Some(o) = resp.as_object_mut() {
            o.insert("answered_by".into(), answered_by.clone());
            if let Err(e) = answered::append(home, &p.name, &items) {
                o.insert("answered_log_error".into(), json!(e));
            }
        }
    };

    let mut v = write(p, &session, &answers, &prior, mode, tools);
    if let Some(busy) = v.get("busy").filter(|b| b.is_object()).cloned() {
        let summary = held_summary(&session, &answers, &questions);
        let mut resp = ask::hold_response(p, home, "answer", &session, &busy, mode, tools, || {
            hold::put_answer(home, p, &session, &summary, &answers, &prior, &busy)
        });
        if let Some(o) = resp.as_object_mut() {
            o.insert("prior_changes".into(), json!(prior));
        }
        // 預かった答えも、答えた記録に残す（書くのは待つ役が後で行う）
        if resp.get("ok") == Some(&json!(true)) {
            record_answers(&mut resp);
        } else if let Some(o) = resp.as_object_mut() {
            o.insert("answered_by".into(), answered_by.clone());
        }
        return Ok(resp);
    }
    // Sakka が答えを受けて書いたときだけ、答えた記録に残す（書けなかった答えは、質問が残るので答え直せる）
    if v.get("ok") == Some(&json!(true)) {
        record_answers(&mut v);
    } else if let Some(o) = v.as_object_mut() {
        o.insert("answered_by".into(), answered_by.clone());
    }
    ledger::record_round(home, &p.name, &v);
    // あとで解ける理由で入れなかった行は、入口の待つ役に覚えさせる（待つ役がいなければ起こし直す）
    crate::enqueue_wait::settle(home, p, &mut v, tools.waiter_exe.as_deref());
    // 待つ役がいない預かりがあれば、起こし直す
    if let Some(exe) = &tools.waiter_exe {
        let _ = hold::ensure_waiter(home, p, exe);
    }
    Ok(v)
}

/// 取り消した問答に答えようとしたときの理由。
fn cancelled_refusal(session: &str) -> String {
    format!(
        "問答「{session}」は gekidan cancel で取り消し済みなので、答えを受け付けません（Sakka は呼んでいません）。\
         続けたいときは、gekidan ask で頼み直してください"
    )
}

/// 目印のある呼び手が本人の答えを渡そうとしたときの理由。
fn owner_refusal(mark: &str, what: &str) -> String {
    format!(
        "目印 {AGENT_MARK_ENV}={mark} の付いた呼び手（エージェント）は、本人の答え（owner）を渡せません（{what}）。\
         代わりに答えるときは、--by を省くか --by proxy にしてください（目印の値つきの代理の答えとして残り、gekidan status に出ます）。\
         本人の答えは、オーナーが目印の無い端末で gekidan answer を打って渡します（sakka も kantoku も呼んでいません）"
    )
}

/// 答えのファイルのうち、`by` が `owner` の答えの id。
fn owner_ids(answers: &Value) -> Vec<String> {
    answers
        .get("answers")
        .and_then(Value::as_array)
        .into_iter()
        .flatten()
        .filter(|a| a.get("by").and_then(Value::as_str) == Some("owner"))
        .map(|a| {
            a.get("id")
                .and_then(Value::as_str)
                .unwrap_or("")
                .to_string()
        })
        .collect()
}

/// `by` を書いていない答えに `by` を入れる。
fn set_missing_by(answers: &mut Value, by: &str) {
    if let Some(arr) = answers.get_mut("answers").and_then(Value::as_array_mut) {
        for a in arr.iter_mut().filter_map(Value::as_object_mut) {
            if a.get("by").is_none_or(Value::is_null) {
                a.insert("by".into(), json!(by));
            }
        }
    }
}

/// `--json` の `answered_by`（`by` は答えがそろっていればその値、混ざっていれば `mixed`。`agent` は目印の値か null）。
fn answered_by_value(answers: &Value, mark: Option<&str>) -> Value {
    let mut bys: Vec<&str> = answers
        .get("answers")
        .and_then(Value::as_array)
        .into_iter()
        .flatten()
        .map(|a| a.get("by").and_then(Value::as_str).unwrap_or("owner"))
        .collect();
    bys.sort_unstable();
    bys.dedup();
    let by = match bys.as_slice() {
        [one] => (*one).to_string(),
        [] => "owner".to_string(),
        _ => "mixed".to_string(),
    };
    json!({ "by": by, "agent": mark })
}

fn inside_refusal(inside: Option<&str>) -> Option<String> {
    ask::mark_refusal_for(inside, "答えられません", "答える", "gekidan answer")
}

/// 人が読む「答えた側」の 1 行（代理の答えのときだけ）。
fn answered_by_line(v: &Value) -> Option<String> {
    let ab = v.get("answered_by")?;
    if ab.get("by").and_then(Value::as_str) == Some("owner") {
        return None;
    }
    let who = match ab.get("agent").and_then(Value::as_str) {
        Some(m) => format!("代理（目印 {m}）"),
        None => "代理".into(),
    };
    Some(format!(
        "答えた側: {who}。代理が答えた質問は gekidan status に出ます（直すときは、そこに出る gekidan ask のコマンドで頼みます）"
    ))
}

fn print_json(v: &Value) {
    println!(
        "{}",
        serde_json::to_string_pretty(v).expect("JSON にできる")
    );
}

/// コマンドの入口。終了コードを返す（0: 書けた・預かった、1: 回したが書けなかった、2: 断った）。
pub fn cmd(args: &[String]) -> u8 {
    let mark = std::env::var(AGENT_MARK_ENV).ok();
    let wants_help = args.iter().any(|a| a == "-h" || a == "--help");
    let wants_json = args.iter().any(|a| a == "--json");
    let refuse = |project: Option<&str>, why: &str| -> u8 {
        if wants_json {
            print_json(&json!({
                "ok": false, "command": "answer", "project": project, "error": why,
                "questions": [], "enqueued": [], "not_enqueued": [],
            }));
        }
        eprintln!("gekidan answer: {why}");
        2
    };
    // 中から呼ばれた印があれば、引数の形によらず断る（何も読まず、どの道具も呼ばない）。
    // 目印 DAIHON_AGENT だけなら受け付ける（答えは代理の答えとして記録する）。
    if !wants_help {
        let inside = std::env::var(INSIDE_RUN_ENV).ok();
        if let Some(why) = inside_refusal(inside.as_deref()) {
            return refuse(None, &why);
        }
    }
    let a = match parse_args(args) {
        Ok(Some(a)) => a,
        Ok(None) => {
            print!("{ANSWER_HELP}");
            return 0;
        }
        Err(e) => return refuse(None, &e),
    };
    let result = match registry::home_dir().and_then(|h| Ok((registry::load()?, h))) {
        Err(e) => Err(Refusal(e)),
        Ok((projects, home)) => run(&a, mark.as_deref(), &home, &projects, &Tools::default()),
    };
    match result {
        Err(Refusal(why)) => refuse(Some(&a.project), &why),
        Ok(v) => {
            if a.json {
                print_json(&v);
            } else {
                print!("{}", ask::render(&v));
                if let Some(line) = answered_by_line(&v) {
                    println!("{line}");
                }
            }
            if v.get("ok") == Some(&json!(true)) {
                0
            } else {
                1
            }
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::os::unix::fs::PermissionsExt;

    fn strings(v: &[&str]) -> Vec<String> {
        v.iter().map(|s| s.to_string()).collect()
    }

    #[test]
    fn args_take_one_answer_or_a_file() {
        let a = parse_args(&strings(&["app", "--id", "q1", "--yes", "--json"]))
            .unwrap()
            .unwrap();
        assert_eq!(
            a.form,
            Form::One {
                id: "q1".into(),
                answer: "yes".into(),
                text: String::new(),
                by: None
            }
        );
        assert!(a.json && a.session.is_none());
        let a = parse_args(&strings(&[
            "app",
            "--id",
            "q1",
            "--text",
            "40 文字まで",
            "--by",
            "proxy",
            "--session",
            "s-1",
        ]))
        .unwrap()
        .unwrap();
        assert_eq!(
            a.form,
            Form::One {
                id: "q1".into(),
                answer: "other".into(),
                text: "40 文字まで".into(),
                by: Some("proxy".into())
            }
        );
        assert_eq!(a.session.as_deref(), Some("s-1"));
        let a = parse_args(&strings(&["app", "a.json"])).unwrap().unwrap();
        assert_eq!(a.form, Form::File("a.json".into()));
        assert!(parse_args(&strings(&["--help"])).unwrap().is_none());
    }

    #[test]
    fn text_dash_reads_stdin_as_is() {
        let raw = "名前は 40 文字まで $(touch x) `touch y` \"二重\" '一重'\n2 行め\n";
        for flag in [vec!["--text", "-"], vec!["--text=-"]] {
            let mut args = strings(&["app", "--id", "q1"]);
            args.extend(strings(&flag));
            let a = parse_args_with(&args, || Ok(raw.to_string()))
                .unwrap()
                .unwrap();
            assert_eq!(
                a.form,
                Form::One {
                    id: "q1".into(),
                    answer: "other".into(),
                    text: "名前は 40 文字まで $(touch x) `touch y` \"二重\" '一重'\n2 行め".into(),
                    by: None
                }
            );
        }
        // 空・空白と改行だけは、標準入力の理由で断る
        for empty in ["", "  \n\n", "\n"] {
            let e = parse_args_with(&strings(&["app", "--id", "q1", "--text", "-"]), || {
                Ok(empty.to_string())
            })
            .unwrap_err();
            assert!(e.contains("標準入力"), "{e}");
        }
        // ほかの答えの印と一緒なら、標準入力を読まずに断る
        for bad in [
            vec!["app", "--id", "q1", "--text", "-", "--yes"],
            vec!["app", "--id", "q1", "--no", "--text=-"],
            vec!["app", "--id", "q1", "--text", "-", "--text", "x"],
            vec!["app", "a.json", "--text", "-"],
        ] {
            let e = parse_args_with(&strings(&bad), || panic!("標準入力を読んだ: {bad:?}"));
            assert!(e.is_err(), "{bad:?}");
        }
        // 引数の --text <文> は今までどおり（標準入力は読まない）
        let a = parse_args_with(&strings(&["app", "--id", "q1", "--text", "a-b"]), || {
            panic!("標準入力を読んだ")
        })
        .unwrap()
        .unwrap();
        assert!(matches!(a.form, Form::One { ref text, .. } if text == "a-b"));
    }

    #[test]
    fn malformed_answers_are_refused() {
        for bad in [
            vec!["app", "--id", "q1"],
            vec!["app", "--id", "q1", "--yes", "--no"],
            vec!["app", "--id", "q1", "--yes", "--text", "x"],
            vec!["app", "--id", "q1", "--yes", "--by", "boss"],
            vec!["app", "--id", "q1", "--text", " "],
            vec!["app", "a.json", "--id", "q1", "--yes"],
            vec!["app", "a.json", "--yes"],
            vec!["app"],
            vec!["app", "--yes"],
        ] {
            assert!(parse_args(&strings(&bad)).is_err(), "{bad:?}");
        }
        assert!(
            parse_args(&strings(&["app", "--id", "q1", "--yes", "--by", "boss"]))
                .unwrap_err()
                .contains("boss")
        );
    }

    #[test]
    fn answer_files_are_checked() {
        assert_eq!(
            check_answers(&json!({"answers":[{"id":"q1","answer":"other","text":"x","by":"proxy"},{"id":"q2","answer":"no"}]})).unwrap(),
            strings(&["q1", "q2"])
        );
        for bad in [
            json!({}),
            json!({"answers": []}),
            json!({"answers": [{"answer": "yes"}]}),
            json!({"answers": [{"id": "q1", "answer": "maybe"}]}),
            json!({"answers": [{"id": "q1", "answer": "other"}]}),
            json!({"answers": [{"id": "q1", "answer": "yes", "by": "boss"}]}),
            json!({"answers": [{"id": "q1", "answer": "yes"}, {"id": "q1", "answer": "no"}]}),
        ] {
            assert!(check_answers(&bad).is_err(), "{bad}");
        }
    }

    fn sessions() -> Vec<Value> {
        vec![
            json!({"session":"s-2","questions":[{"id":"q1","question":"二つ目？"}],"changes":[]}),
            json!({"session":"s-1","questions":[{"id":"q1","question":"一つ目？"},{"id":"q2","question":"b？"}],"changes":["+ a [P3]: x"]}),
            json!({"session":"s-0","questions":[],"changes":[]}),
        ]
    }

    #[test]
    fn the_session_is_picked_by_question_id() {
        let ss = sessions();
        assert_eq!(
            pick_session(&ss, &strings(&["q2"]), None).unwrap()["session"],
            json!("s-1")
        );
        let e = pick_session(&ss, &strings(&["q1"]), None).unwrap_err();
        assert!(
            e.contains("s-1") && e.contains("s-2") && e.contains("--session"),
            "{e}"
        );
        assert_eq!(
            pick_session(&ss, &strings(&["q1"]), Some("s-2")).unwrap()["session"],
            json!("s-2")
        );
        assert!(pick_session(&ss, &strings(&["q-nope"]), None)
            .unwrap_err()
            .contains("q-nope"));
        assert!(pick_session(&ss, &strings(&["q1"]), Some("s-9"))
            .unwrap_err()
            .contains("s-9"));
        assert!(pick_session(&ss, &strings(&["q2"]), Some("s-2"))
            .unwrap_err()
            .contains("q2"));
    }

    fn tmp(name: &str) -> PathBuf {
        let d = std::env::temp_dir().join(format!(
            "gekidan-answer-test-{name}-{}-{}",
            std::process::id(),
            std::time::SystemTime::now()
                .duration_since(std::time::UNIX_EPOCH)
                .unwrap()
                .as_nanos()
        ));
        fs::create_dir_all(&d).unwrap();
        d
    }

    /// 偽の sakka（sessions には決めた一覧、answer には決めた JSON と終了コード）と、偽の kantoku。
    fn fake_tools(d: &Path, sessions_json: &str, answer_json: &str, answer_code: i32) -> Tools {
        let sakka = d.join("sakka");
        fs::write(
            &sakka,
            format!(
                "#!/bin/sh\necho \"$@\" >> '{log}'\n\
                 if [ \"$1\" = sessions ]; then cat <<'EOF'\n{sessions_json}\nEOF\nexit 0; fi\n\
                 for a in \"$@\"; do last=\"$a\"; done\ncp \"$last\" '{ans}'\n\
                 cat <<'EOF'\n{answer_json}\nEOF\nexit {answer_code}\n",
                log = d.join("sakka.log").display(),
                ans = d.join("answers-seen.json").display(),
            ),
        )
        .unwrap();
        let kantoku = d.join("kantoku");
        fs::write(
            &kantoku,
            format!(
                "#!/bin/sh\necho \"$@\" >> '{log}'\n\
                 case \"$1 $2\" in\n\
                 'fix --enqueue') echo \"{{\\\"outcome\\\":\\\"added\\\",\\\"scenario\\\":\\\"$3\\\"}}\";;\n\
                 'auto-fix --json') echo '{{\"repos\":[]}}';;\n\
                 esac\n",
                log = d.join("kantoku.log").display()
            ),
        )
        .unwrap();
        for f in [&sakka, &kantoku] {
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

    fn one(id: &str) -> AnswerArgs {
        AnswerArgs {
            project: "app".into(),
            form: Form::One {
                id: id.into(),
                answer: "yes".into(),
                text: String::new(),
                by: Some("owner".into()),
            },
            session: None,
            json: true,
        }
    }

    const SESSIONS: &str = r#"{"sessions":[{"session":"s-1","questions":[{"id":"q1","question":"絞りますか？"}],"changes":["+ session-rename [P3] @solo-dev: 名前"],"approvals":[]}]}"#;

    #[test]
    fn a_clean_answer_enqueues_scenarios_from_earlier_rounds() {
        let d = tmp("clean");
        let p = project(&d);
        let tools = fake_tools(
            &d,
            SESSIONS,
            r#"{"ok":true,"changes":[],"questions":[],"approvals":[],"session":"s-1","commit":{"made":false,"id":null}}"#,
            0,
        );
        let v = run(&one("q1"), None, &d, std::slice::from_ref(&p), &tools).unwrap();
        assert_eq!(v["ok"], json!(true));
        assert_eq!(v["questions"], json!([]));
        assert_eq!(v["enqueued"], json!(["session-rename"]));
        let log = fs::read_to_string(d.join("sakka.log")).unwrap();
        assert!(log.contains("answer --session s-1 --json"), "{log}");
        let seen: Value =
            serde_json::from_str(&fs::read_to_string(d.join("answers-seen.json")).unwrap())
                .unwrap();
        assert_eq!(seen["answers"][0]["id"], json!("q1"));
        assert_eq!(seen["answers"][0]["by"], json!("owner"));
        let text = ask::render(&v);
        assert!(text.starts_with("gekidan answer: app"), "{text}");
        assert!(text.contains("足した行・変えた行: なし") && text.contains("+ session-rename"));
        // 次に同じ問答で答えるときも、前の回の差分が控えから分かる
        assert_eq!(
            ledger::load(&d, "app", "s-1"),
            strings(&["+ session-rename [P3] @solo-dev: 名前"])
        );
        assert_eq!(fs::read_dir(d.join("app")).unwrap().count(), 0);
        let _ = fs::remove_dir_all(&d);
    }

    #[test]
    fn a_remaining_question_keeps_scenarios_out() {
        let d = tmp("again");
        let p = project(&d);
        let tools = fake_tools(
            &d,
            SESSIONS,
            r#"{"ok":true,"changes":[],"questions":[{"id":"q2","question":"古い名前も出しますか？"}],"approvals":[],"session":"s-1"}"#,
            0,
        );
        let v = run(&one("q1"), None, &d, std::slice::from_ref(&p), &tools).unwrap();
        assert_eq!(v["enqueued"], json!([]));
        assert_eq!(v["not_enqueued"][0]["scenario"], json!("session-rename"));
        assert!(v["not_enqueued"][0]["reason"]
            .as_str()
            .unwrap()
            .contains("質問"));
        assert!(ask::render(&v).contains("gekidan answer app --id q2"));
        let log = fs::read_to_string(d.join("kantoku.log")).unwrap_or_default();
        assert!(!log.contains("--enqueue"));
        let _ = fs::remove_dir_all(&d);
    }

    #[test]
    fn a_busy_daemon_holds_the_answer() {
        let d = tmp("busy");
        let p = project(&d);
        let tools = fake_tools(
            &d,
            SESSIONS,
            r#"{"ok":false,"busy":{"scenario":"session-handoff","ends_by":"2026-12-06T23:59:00+09:00","pid":1},"error":"回しています"}"#,
            ask::SAKKA_BUSY,
        );
        let v = run(&one("q1"), None, &d, std::slice::from_ref(&p), &tools).unwrap();
        assert_eq!(v["ok"], json!(true));
        assert!(!v["held"]["id"].as_str().unwrap().is_empty());
        assert!(v["held"]["ends_by"].as_str().unwrap().contains("23:59"));
        let held = hold::list(&d, "app");
        assert_eq!(held.len(), 1);
        assert_eq!(held[0].kind, "answer");
        assert_eq!(held[0].raw["session"], json!("s-1"));
        assert_eq!(held[0].raw["answers"]["answers"][0]["id"], json!("q1"));
        assert!(held[0].status_json()["summary"]
            .as_str()
            .unwrap()
            .contains("絞りますか？"));
        assert!(ask::render(&v).contains("答えを預かりました"));
        let log = fs::read_to_string(d.join("kantoku.log")).unwrap_or_default();
        assert!(!log.contains("--enqueue"));
        // 預かった答えを書かせると、前の回の差分のシナリオが入る
        let tools = fake_tools(
            &d,
            SESSIONS,
            r#"{"ok":true,"changes":[],"questions":[],"approvals":[],"session":"s-1"}"#,
            0,
        );
        let v = write_held(&p, &held[0], EnqueuePolicy::DEFAULT, &tools);
        assert_eq!(v["enqueued"], json!(["session-rename"]));
        let _ = fs::remove_dir_all(&d);
    }

    const CLEAN: &str = r#"{"ok":true,"changes":[],"questions":[],"approvals":[],"session":"s-1","commit":{"made":false,"id":null}}"#;

    #[test]
    fn a_marked_caller_answers_as_proxy_with_its_mark() {
        let d = tmp("marked");
        let p = project(&d);
        let tools = fake_tools(&d, SESSIONS, CLEAN, 0);
        let mut a = one("q1");
        if let Form::One { by, .. } = &mut a.form {
            *by = None;
        }
        let v = run(
            &a,
            Some("secretary-x"),
            &d,
            std::slice::from_ref(&p),
            &tools,
        )
        .unwrap();
        assert_eq!(v["ok"], json!(true));
        assert_eq!(
            v["answered_by"],
            json!({"by": "proxy", "agent": "secretary-x"})
        );
        assert_eq!(v["enqueued"], json!(["session-rename"]));
        let seen: Value =
            serde_json::from_str(&fs::read_to_string(d.join("answers-seen.json")).unwrap())
                .unwrap();
        assert_eq!(seen["answers"][0]["by"], json!("proxy"));
        let log = answered::load(&d, "app");
        assert_eq!(log.len(), 1);
        assert_eq!(log[0]["question"], json!("絞りますか？"));
        assert_eq!(log[0]["agent"], json!("secretary-x"));
        assert_eq!(log[0]["by"], json!("proxy"));
        let pa = answered::proxy_answers(&d, "app", timeutil::now_unix(), 7);
        assert_eq!(pa.len(), 1);
        assert!(pa[0]["next"].as_str().unwrap().contains("gekidan ask app"));
        assert!(answered_by_line(&v).unwrap().contains("secretary-x"));
        let _ = fs::remove_dir_all(&d);
    }

    #[test]
    fn an_unmarked_proxy_answer_has_no_agent_and_owner_answers_are_not_listed() {
        let d = tmp("unmarked");
        let p = project(&d);
        let tools = fake_tools(&d, SESSIONS, CLEAN, 0);
        let mut a = one("q1");
        if let Form::One { by, .. } = &mut a.form {
            *by = Some("proxy".into());
        }
        let v = run(&a, None, &d, std::slice::from_ref(&p), &tools).unwrap();
        assert_eq!(v["answered_by"], json!({"by": "proxy", "agent": null}));
        let log = answered::load(&d, "app");
        assert!(log[0].get("agent").is_none());
        let v = run(&one("q1"), None, &d, std::slice::from_ref(&p), &tools).unwrap();
        assert_eq!(v["answered_by"], json!({"by": "owner", "agent": null}));
        assert!(answered_by_line(&v).is_none());
        let pa = answered::proxy_answers(&d, "app", timeutil::now_unix(), 7);
        assert_eq!(pa.len(), 1);
        assert_eq!(pa[0]["agent"], Value::Null);
        let _ = fs::remove_dir_all(&d);
    }

    #[test]
    fn a_marked_caller_cannot_pass_owner_answers() {
        let d = tmp("owner");
        let p = project(&d);
        let tools = fake_tools(&d, SESSIONS, CLEAN, 0);
        let ps = std::slice::from_ref(&p);
        // --by owner
        let e = run(&one("q1"), Some("secretary-x"), &d, ps, &tools).unwrap_err();
        assert!(
            e.0.contains("DAIHON_AGENT") && e.0.contains("owner"),
            "{}",
            e.0
        );
        // 答えのファイルの by が owner
        let f = d.join("answers.json");
        fs::write(
            &f,
            r#"{"answers":[{"id":"q1","answer":"yes","by":"owner"}]}"#,
        )
        .unwrap();
        let a = AnswerArgs {
            project: "app".into(),
            form: Form::File(f.clone()),
            session: Some("s-1".into()),
            json: false,
        };
        let e = run(&a, Some("secretary-x"), &d, ps, &tools).unwrap_err();
        assert!(
            e.0.contains("DAIHON_AGENT") && e.0.contains("q1"),
            "{}",
            e.0
        );
        assert!(!d.join("sakka.log").exists() && !d.join("kantoku.log").exists());
        assert!(answered::load(&d, "app").is_empty());
        // by の無い答えは、目印があれば代理の答えとして渡す
        fs::write(&f, r#"{"answers":[{"id":"q1","answer":"no"}]}"#).unwrap();
        let v = run(&a, Some("secretary-x"), &d, ps, &tools).unwrap();
        assert_eq!(
            v["answered_by"],
            json!({"by": "proxy", "agent": "secretary-x"})
        );
        let seen: Value =
            serde_json::from_str(&fs::read_to_string(d.join("answers-seen.json")).unwrap())
                .unwrap();
        assert_eq!(seen["answers"][0]["by"], json!("proxy"));
        let _ = fs::remove_dir_all(&d);
    }

    #[test]
    fn refusals_start_no_agent() {
        let d = tmp("refuse");
        let p = project(&d);
        let tools = fake_tools(&d, SESSIONS, "{}", 0);
        let ps = std::slice::from_ref(&p);
        let e = run(&one("q1"), Some("caller-x"), &d, ps, &tools).unwrap_err();
        assert!(e.0.contains("DAIHON_AGENT"));
        assert!(!d.join("sakka.log").exists() && !d.join("kantoku.log").exists());
        let mut a = one("q1");
        a.project = "nope".into();
        assert!(run(&a, None, &d, ps, &tools)
            .unwrap_err()
            .0
            .contains("nope"));
        assert!(run(&one("q-nope"), None, &d, ps, &tools)
            .unwrap_err()
            .0
            .contains("q-nope"));
        let mut a = one("q1");
        a.session = Some("s-9".into());
        assert!(run(&a, None, &d, ps, &tools).unwrap_err().0.contains("s-9"));
        // 読んだのは sessions だけで、answer（エージェントの起動）は呼んでいない
        let log = fs::read_to_string(d.join("sakka.log")).unwrap_or_default();
        assert!(log.lines().all(|l| l.starts_with("sessions")), "{log}");
        assert!(!d.join("kantoku.log").exists());
        let _ = fs::remove_dir_all(&d);
    }
}
