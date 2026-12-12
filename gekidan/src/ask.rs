//! `gekidan ask <プロジェクトの名前> <文>`: やりたいことを文で頼む。
//!
//! 1. 文を依頼のファイル（`## 今回やってほしいこと` の下に文）にして、`sakka brief --json` を登録した場所で 1 回呼ぶ。
//!    依頼のファイルは一時フォルダに置き、終わったら消す（プロジェクトの中には何も置かない）。
//! 2. 質問が残らず、承認が要るペルソナも無ければ、今回の差分のうち足した・変えたシナリオを、
//!    1 つずつ `kantoku fix --enqueue <シナリオ> --root <場所>` で順番待ちに入れる。
//!    設定 `<登録の置き場>/config.json` の `enqueue` が `review` なら入れず、入れるときのコマンドを返す。
//! 3. 足した行・変えた行、質問と答えるコマンド、承認が要るペルソナ、入れたもの・入れなかったもの（理由つき）、
//!    デーモンがそのプロジェクトを回しているかを返す（`--json` なら 1 つの JSON のオブジェクト）。
//!
//! 環境に中から呼ばれた印 `GEKIDAN_INSIDE_RUN`（修正ループの開発役や、Sakka が起動したエージェント）があるときは、
//! どの道具も呼ばずに断る（作っている途中のエージェントが、自分で次の仕事を増やせないように）。
//! 目印 `DAIHON_AGENT` だけのとき（秘書など、外から呼ぶエージェント）は、目印の無いときと同じに受け付ける。台本のファイルは自分では読み書きしない。承認と人の確認を記録する口は持たない。

use crate::enqueue_wait;
use crate::hold;
use crate::ledger;
use crate::registry::{self, Project};
use crate::status::sh_quote;
use serde_json::{json, Map, Value};
use std::fs;
use std::io::{ErrorKind, Read};
use std::path::{Path, PathBuf};
use std::process::{Command, Stdio};

/// 目印の環境変数（作業中のエージェント）。
pub const AGENT_MARK_ENV: &str = "DAIHON_AGENT";
/// 中から呼ばれた印の環境変数（修正ループの開発役や、Sakka が起動したエージェントに付く）。
pub const INSIDE_RUN_ENV: &str = "GEKIDAN_INSIDE_RUN";
/// 設定ファイルの名前（登録の置き場の中）。
pub const CONFIG_FILE: &str = "config.json";

pub const ASK_HELP: &str = "\
使い方:
  gekidan ask <プロジェクトの名前> <文> [--json]
  gekidan ask <プロジェクトの名前> --file <ファイル> [--json]
  gekidan ask <プロジェクトの名前> - [--json]          文を標準入力から読む

やりたいことを文で頼む。Sakka（sakka brief）が 1 回で、一覧の 1 行と詳細（要件・手順・チェック）まで書く。
質問が残らず、承認が要るペルソナも無ければ、足した・変えたシナリオを kantoku fix --enqueue で順番待ちに入れる。
デーモンが修正ループを回しているあいだ（sakka brief が 75 で断ったとき）は、頼みを <登録の置き場>/held/ に預かり、
預かったことと書き始める見込みを返して終わる。待つ役が、回し終わったのを見て Sakka に書かせ、順番待ちに入れる
（見る間隔は GEKIDAN_HOLD_POLL、例 1s。既定 10 秒）。預かっている頼みは gekidan status に出る。
<登録の置き場>/config.json の \"enqueue\" が \"review\" なら入れずに、入れるときのコマンドを返す（既定は \"now\"）。
環境に GEKIDAN_INSIDE_RUN（修正ループや Sakka の実行の中から呼ばれた印）があるときは断る。
DAIHON_AGENT（エージェントの目印）だけのとき（秘書など、外から呼ぶエージェント）は受け付ける。
";

/// 「すぐ入れる」か「読んでから入れる」か。
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum EnqueueMode {
    Now,
    Review,
}

impl EnqueueMode {
    pub fn as_str(self) -> &'static str {
        match self {
            EnqueueMode::Now => "now",
            EnqueueMode::Review => "review",
        }
    }
}

/// 効いている入れ方の出どころ（プロジェクトの設定・全体の設定・既定）。
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum EnqueueSource {
    Project,
    Config,
    Default,
}

impl EnqueueSource {
    pub fn as_str(self) -> &'static str {
        match self {
            EnqueueSource::Project => "project",
            EnqueueSource::Config => "config",
            EnqueueSource::Default => "default",
        }
    }
}

/// 効いている入れ方と、その出どころ。
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct EnqueuePolicy {
    pub mode: EnqueueMode,
    pub source: EnqueueSource,
}

impl EnqueuePolicy {
    /// どちらの設定も無いとき（すぐ入れる）。
    pub const DEFAULT: EnqueuePolicy = EnqueuePolicy {
        mode: EnqueueMode::Now,
        source: EnqueueSource::Default,
    };
}

/// sakka brief が「デーモンが回している」で断るときの終了コード（EX_TEMPFAIL）。
pub const SAKKA_BUSY: i32 = 75;

/// 呼ぶ道具の名前（テストでは偽の道具に差し替える）。
#[derive(Debug, Clone)]
pub struct Tools {
    pub sakka: String,
    pub kantoku: String,
    /// sakka に足す環境（預かりに残した代役の指定など）。
    pub sakka_env: Vec<(String, String)>,
    /// 預けたときに起こす待つ役の実行ファイル（None なら起こさない）。
    pub waiter_exe: Option<PathBuf>,
}

impl Default for Tools {
    fn default() -> Self {
        Tools {
            sakka: "sakka".into(),
            kantoku: "kantoku".into(),
            sakka_env: Vec::new(),
            waiter_exe: std::env::current_exe().ok(),
        }
    }
}

/// 引数を読んだ結果。
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct AskArgs {
    pub project: String,
    pub text: TextSource,
    pub json: bool,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub enum TextSource {
    Arg(String),
    File(PathBuf),
    Stdin,
}

/// 断るとき（どの道具も呼ばない）。`--json` なら `ok: false` の JSON も出す。
#[derive(Debug)]
pub struct Refusal(pub String);

pub fn parse_args(args: &[String]) -> Result<Option<AskArgs>, String> {
    let mut json = false;
    let mut file: Option<PathBuf> = None;
    let mut pos: Vec<String> = Vec::new();
    let mut i = 0;
    while i < args.len() {
        let a = args[i].as_str();
        match a {
            "--json" => json = true,
            "-h" | "--help" => return Ok(None),
            "--file" => {
                let v = args
                    .get(i + 1)
                    .ok_or("--file のあとにファイルを書いてください")?;
                file = Some(PathBuf::from(v));
                i += 1;
            }
            "--" => {
                pos.extend(args[i + 1..].iter().cloned());
                break;
            }
            _ if a.starts_with("--file=") => file = Some(PathBuf::from(&a["--file=".len()..])),
            _ if a.starts_with("--") => return Err(format!("知らない引数です: {a}")),
            _ => pos.push(a.to_string()),
        }
        i += 1;
    }
    let mut pos = pos.into_iter();
    let project = pos
        .next()
        .ok_or("頼むプロジェクトの名前を書いてください（gekidan ask <プロジェクトの名前> <文>）")?;
    let rest: Vec<String> = pos.collect();
    let text = match (file, rest.as_slice()) {
        (Some(f), []) => TextSource::File(f),
        (Some(_), _) => {
            return Err("文は、引数・--file・-（標準入力）のどれか 1 つで渡してください".into())
        }
        (None, [one]) if one == "-" => TextSource::Stdin,
        (None, [one]) => TextSource::Arg(one.clone()),
        (None, []) => {
            return Err("頼む文を書いてください（引数、--file <ファイル>、- で標準入力）".into())
        }
        (None, _) => {
            return Err("文は 1 つの引数で渡してください（空白を含むときは \"…\" で囲む）".into())
        }
    };
    Ok(Some(AskArgs {
        project,
        text,
        json,
    }))
}

/// 中から呼ばれた印（`GEKIDAN_INSIDE_RUN` の値）があれば断る理由。
pub fn mark_refusal(inside: Option<&str>) -> Option<String> {
    mark_refusal_for(inside, "頼めません", "頼む", "gekidan ask")
}

/// 中から呼ばれた印（`GEKIDAN_INSIDE_RUN` の値）があれば断る理由
/// （`cant`: 「頼めません」など、`verb`: 「頼む」など、`cmd`: 打つコマンド）。
pub fn mark_refusal_for(inside: Option<&str>, cant: &str, verb: &str, cmd: &str) -> Option<String> {
    let m = inside.map(str::trim).filter(|m| !m.is_empty())?;
    Some(format!(
        "修正ループや Sakka の実行の中から呼ばれた所（環境変数 {INSIDE_RUN_ENV}={m} が付いている）からは{cant}。\
         中から呼ばれたエージェントが、自分で次の仕事を増やせないようにするためです。\
         {verb}ときは、人か外から呼ぶエージェントが、{INSIDE_RUN_ENV} の無い端末で {cmd} を打ってください（sakka も kantoku も呼んでいません）"
    ))
}

/// 効いている入れ方を決める。効く順は、プロジェクトの `enqueue`（`projects.json`）、
/// 全体の設定（`config.json` の `enqueue`）、既定の `now`。
pub fn resolve_mode(home: &Path, project: &str) -> Result<EnqueuePolicy, String> {
    match registry::enqueue_of(home, project)?.as_deref() {
        Some("now") => {
            return Ok(EnqueuePolicy {
                mode: EnqueueMode::Now,
                source: EnqueueSource::Project,
            })
        }
        Some("review") => {
            return Ok(EnqueuePolicy {
                mode: EnqueueMode::Review,
                source: EnqueueSource::Project,
            })
        }
        None => {}
        Some(other) => {
            return Err(format!(
                "projects.json のプロジェクト「{project}」の \"enqueue\" は \"now\" か \"review\" にしてください（いまは \"{other}\"。gekidan project set {project} --enqueue now|review|default で直せます）"
            ))
        }
    }
    Ok(match load_config_mode(home)? {
        Some(mode) => EnqueuePolicy {
            mode,
            source: EnqueueSource::Config,
        },
        None => EnqueuePolicy::DEFAULT,
    })
}

/// 全体の設定だけで決めた入れ方（`config.json` の `enqueue`。無ければ既定の `now`）。
/// プロジェクトの設定は見ない（プロジェクトごとの入れ方は `resolve_mode`）。
#[cfg_attr(not(test), allow(dead_code))]
pub fn load_mode(home: &Path) -> Result<EnqueueMode, String> {
    Ok(load_config_mode(home)?.unwrap_or(EnqueuePolicy::DEFAULT.mode))
}

/// 全体の設定（`config.json`）の `enqueue`（ファイルが無い・`enqueue` が無いときは `None`）。
pub fn load_config_mode(home: &Path) -> Result<Option<EnqueueMode>, String> {
    let file = home.join(CONFIG_FILE);
    let text = match fs::read_to_string(&file) {
        Ok(t) => t,
        Err(e) if e.kind() == ErrorKind::NotFound => return Ok(None),
        Err(e) => return Err(format!("{} が読めません: {e}", file.display())),
    };
    let v: Value = serde_json::from_str(&text)
        .map_err(|e| format!("{} が JSON として読めません: {e}", file.display()))?;
    match v.get("enqueue") {
        None | Some(Value::Null) => Ok(None),
        Some(Value::String(s)) if s == "now" => Ok(Some(EnqueueMode::Now)),
        Some(Value::String(s)) if s == "review" => Ok(Some(EnqueueMode::Review)),
        Some(other) => Err(format!(
            "{} の \"enqueue\" は \"now\"（すぐ入れる）か \"review\"（読んでから入れる）にしてください（いまは {other}）",
            file.display()
        )),
    }
}

/// 「入れない」設定で入れなかった行の理由（入れるコマンド `cmd` と、プロジェクトの設定なら戻すコマンドつき）。
pub fn review_reason(project: &str, source: EnqueueSource, cmd: &str) -> String {
    if source == EnqueueSource::Project {
        format!(
            "プロジェクトの設定（projects.json の {project} の enqueue が review）で、入口は順番待ちに入れていません。\
             入れるには: {cmd}（このプロジェクトで入口がすぐ入れるように戻すには: gekidan project set {} --enqueue now）",
            sh_quote(project)
        )
    } else {
        format!(
            "「読んでから入れる」設定（config.json の enqueue が review）のため入れていません。読んでから入れるには: {cmd}"
        )
    }
}

/// 依頼のファイルの中身。
pub fn brief_text(text: &str) -> String {
    format!(
        "# 頼み（gekidan ask）\n\n\
         ## 今回やってほしいこと\n\n\
         {}\n\n\
         ## 書き方のお願い\n\n\
         - 一覧（scenarios.md）に 1 行を足す・直すだけで終えず、そのシナリオの詳細（概要・要件・手順とチェック）まで、この 1 回で書いてください。\
         質問が残らなければ、書いたシナリオはそのまま開発の順番待ちに入ります。\n\
         - 決められないこと・足りない情報は、推測で埋めずに `sakka-questions` の囲みで聞いてください。\n",
        text.trim()
    )
}

/// `changes` の行から、足した・変えたシナリオの id を拾う（`+ ` か `~ ` で始まり、次の語がシナリオの id の形のもの）。
/// `+ ペルソナ @…`・`+ 先行調査 …`・見送り・消した行は拾わない。同じ id は 1 回だけ。
pub fn scenario_ids(changes: &[String]) -> Vec<String> {
    let mut out: Vec<String> = Vec::new();
    for c in changes {
        let Some(rest) = c.strip_prefix("+ ").or_else(|| c.strip_prefix("~ ")) else {
            continue;
        };
        let id: String = rest
            .chars()
            .take_while(|ch| ch.is_ascii_alphanumeric() || matches!(ch, '-' | '_' | '.'))
            .collect();
        if id.is_empty() || !id.starts_with(|ch: char| ch.is_ascii_alphanumeric()) {
            continue;
        }
        let after = rest[id.len()..].chars().next();
        if !matches!(after, None | Some(' ') | Some(':') | Some('（')) {
            continue;
        }
        if !out.contains(&id) {
            out.push(id);
        }
    }
    out
}

/// 道具を 1 回呼んだ結果。
pub(crate) struct Ran {
    pub(crate) code: Option<i32>,
    pub(crate) stdout: String,
    pub(crate) stderr: String,
}

/// 起動が Text file busy（ETXTBSY）で失敗したときに、やり直す回数の上限。
const MAX_BUSY_ATTEMPTS: u32 = 50;

/// ETXTBSY の番号（Linux でも macOS でも 26）。
const ETXTBSY: i32 = 26;

/// 起動が ETXTBSY で失敗したら、少し待って、上限の回数までやり直す。
///
/// Linux では、書いたばかりの実行ファイルを起動したとき、同じころにほかのスレッドが
/// fork した子プロセスが、まだ exec する前で、そのファイルの書き込み用の口を
/// 持ったままのことがあり、起動が「Text file busy」で失敗する。子プロセスはすぐ
/// exec して口を閉じるので、少し待ってやり直せば起動できる。ETXTBSY 以外の失敗は
/// やり直さずにそのまま返す。
pub(crate) fn retrying_busy<T>(
    mut spawn: impl FnMut() -> std::io::Result<T>,
) -> std::io::Result<T> {
    let mut attempt = 1;
    loop {
        match spawn() {
            Err(e) if is_text_file_busy(&e) && attempt < MAX_BUSY_ATTEMPTS => {
                std::thread::sleep(std::time::Duration::from_millis(10 * u64::from(attempt)));
                attempt += 1;
            }
            r => return r,
        }
    }
}

fn is_text_file_busy(e: &std::io::Error) -> bool {
    e.kind() == ErrorKind::ExecutableFileBusy || e.raw_os_error() == Some(ETXTBSY)
}

pub(crate) fn run_tool(dir: &Path, tool: &str, args: &[&str]) -> Result<Ran, String> {
    run_tool_env(dir, tool, args, &[])
}

fn run_tool_env(
    dir: &Path,
    tool: &str,
    args: &[&str],
    env: &[(String, String)],
) -> Result<Ran, String> {
    let shown = format!("{} {}", tool, args.join(" "));
    let out = retrying_busy(|| {
        Command::new(tool)
            .args(args)
            .envs(env.iter().map(|(k, v)| (k.as_str(), v.as_str())))
            .current_dir(dir)
            .stdin(Stdio::null())
            .stdout(Stdio::piped())
            .stderr(Stdio::piped())
            .output()
    })
    .map_err(|e| match e.kind() {
        ErrorKind::NotFound => {
            format!("{tool} が PATH に見つかりません（{shown} を打てませんでした）")
        }
        _ => format!("{shown} を起動できません: {e}"),
    })?;
    Ok(Ran {
        code: out.status.code(),
        stdout: String::from_utf8_lossy(&out.stdout).into_owned(),
        stderr: String::from_utf8_lossy(&out.stderr).into_owned(),
    })
}

pub(crate) fn first_line(s: &str) -> String {
    let l = s
        .lines()
        .map(str::trim)
        .find(|l| !l.is_empty())
        .unwrap_or("");
    let l: String = l.split_whitespace().collect::<Vec<_>>().join(" ");
    if l.chars().count() > 300 {
        l.chars().take(300).collect::<String>() + "…"
    } else {
        l
    }
}

fn last_lines(s: &str, n: usize) -> String {
    let lines: Vec<&str> = s.lines().filter(|l| !l.trim().is_empty()).collect();
    lines[lines.len().saturating_sub(n)..].join(" / ")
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

pub(crate) fn code_text(code: Option<i32>) -> String {
    code.map(|c| c.to_string())
        .unwrap_or_else(|| "（シグナル）".into())
}

/// 依頼・答えのファイルを一時フォルダに置く（プロジェクトの中には置かない）。終わったら消す。
pub(crate) struct TempFile {
    dir: PathBuf,
    pub(crate) file: PathBuf,
}

impl TempFile {
    pub(crate) fn create(kind: &str, name: &str, text: &str) -> Result<Self, String> {
        let dir = unique_temp_dir(&format!("gekidan-{kind}"))
            .map_err(|e| format!("一時ファイルの置き場が作れません: {e}"))?;
        let file = dir.join(name);
        fs::write(&file, text)
            .map_err(|e| format!("一時ファイル {} に書けません: {e}", file.display()))?;
        Ok(TempFile { dir, file })
    }
}

/// 一時フォルダの下に、ほかと重ならない新しいフォルダを作る。
///
/// 名前はプロセス番号・時刻・プロセスの中の通し番号で決める。時計の刻みが粗い
/// （macOS はマイクロ秒刻み）と、同じプロセスの中で同時に作ったフォルダの時刻が
/// 同じになることがあるので、通し番号で分ける。さらに `create_dir` で、すでにある
/// フォルダは使わずに次の番号を試す（ほかのプロセスとも重ならない）。
pub(crate) fn unique_temp_dir(prefix: &str) -> std::io::Result<PathBuf> {
    use std::sync::atomic::{AtomicU64, Ordering};
    static SEQ: AtomicU64 = AtomicU64::new(0);
    let base = std::env::temp_dir();
    fs::create_dir_all(&base)?;
    loop {
        let nanos = std::time::SystemTime::now()
            .duration_since(std::time::UNIX_EPOCH)
            .map(|d| d.as_nanos())
            .unwrap_or(0);
        let n = SEQ.fetch_add(1, Ordering::SeqCst);
        let dir = base.join(format!("{prefix}-{}-{nanos}-{n}", std::process::id()));
        match fs::create_dir(&dir) {
            Ok(()) => return Ok(dir),
            Err(e) if e.kind() == ErrorKind::AlreadyExists => continue,
            Err(e) => return Err(e),
        }
    }
}

impl Drop for TempFile {
    fn drop(&mut self) {
        let _ = fs::remove_dir_all(&self.dir);
    }
}

/// 頼む文を読む。
pub fn read_text(src: &TextSource) -> Result<String, String> {
    let text = match src {
        TextSource::Arg(s) => s.clone(),
        TextSource::File(f) => fs::read_to_string(f)
            .map_err(|e| format!("文のファイル {} が読めません: {e}", f.display()))?,
        TextSource::Stdin => {
            let mut s = String::new();
            std::io::stdin()
                .read_to_string(&mut s)
                .map_err(|e| format!("標準入力から文が読めません: {e}"))?;
            s
        }
    };
    if text.trim().is_empty() {
        return Err("頼む文が空です（何をしてほしいかを 1 文以上で書いてください）".into());
    }
    Ok(text)
}

/// 頼みを回す。`inside` は中から呼ばれた印（`GEKIDAN_INSIDE_RUN`）の値。断るとき（印・登録していない名前・空の文・設定の誤り）は `Err`。
/// 回したときは返事の JSON（`ok` が `false` のこともある）。
pub fn run(
    a: &AskArgs,
    inside: Option<&str>,
    home: &Path,
    projects: &[Project],
    tools: &Tools,
) -> Result<Value, Refusal> {
    if let Some(why) = mark_refusal(inside) {
        return Err(Refusal(why));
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
    let text = read_text(&a.text).map_err(Refusal)?;
    let mode = resolve_mode(home, &p.name).map_err(Refusal)?;
    let v = ask(p, &text, mode, tools);
    if let Some(busy) = v.get("busy").filter(|b| b.is_object()).cloned() {
        return Ok(hold_response(
            p,
            home,
            "ask",
            "",
            &busy,
            mode,
            tools,
            || hold::put(home, p, &text, &busy),
        ));
    }
    let mut v = v;
    ledger::record_round(home, &p.name, &v);
    // あとで解ける理由で入れなかった行は、入口の待つ役に覚えさせる（待つ役がいなければ起こし直す）
    enqueue_wait::settle(home, p, &mut v, tools.waiter_exe.as_deref());
    // 待つ役がいない預かりがあれば、起こし直す（自分の頼みを書かせ終えてから）
    if let Some(exe) = &tools.waiter_exe {
        let _ = hold::ensure_waiter(home, p, exe);
    }
    Ok(v)
}

/// Sakka が 75（デーモンが回している）で断ったとき: `put` で頼み・答えを預かり、待つ役を起こして返す。
#[allow(clippy::too_many_arguments)]
pub(crate) fn hold_response(
    p: &Project,
    home: &Path,
    command: &str,
    session: &str,
    busy: &Value,
    mode: EnqueuePolicy,
    tools: &Tools,
    put: impl FnOnce() -> Result<hold::Held, String>,
) -> Value {
    let dir = p.path.as_path();
    let root = p.path.to_string_lossy().into_owned();
    let mut resp = Map::new();
    resp.insert("ok".into(), json!(false));
    resp.insert("command".into(), json!(command));
    resp.insert("project".into(), json!(p.name));
    resp.insert("path".into(), json!(root));
    resp.insert("enqueue_mode".into(), json!(mode.mode.as_str()));
    resp.insert("enqueue_source".into(), json!(mode.source.as_str()));
    let s = |k: &str| {
        busy.get(k)
            .and_then(Value::as_str)
            .unwrap_or("")
            .to_string()
    };
    let mut error = Value::Null;
    match put() {
        Err(e) => {
            error = json!(format!(
                "デーモンが修正ループを回しているので Sakka が断りました。預かろうとしましたが、預けられませんでした: {e}"
            ));
        }
        Ok(h) => {
            let (waiter_pid, waiter_error) = match &tools.waiter_exe {
                None => (Value::Null, Value::Null),
                Some(exe) => match hold::ensure_waiter(home, p, exe) {
                    Ok(pid) => (json!(pid), Value::Null),
                    Err(e) => (Value::Null, json!(e)),
                },
            };
            resp.insert("ok".into(), json!(true));
            resp.insert(
                "held".into(),
                json!({
                    "id": h.id,
                    "at": h.at,
                    "scenario": s("scenario"),
                    "ends_by": s("ends_by"),
                    "started_at": s("started_at"),
                    "file": h.file.to_string_lossy(),
                    "waiter_pid": waiter_pid,
                    "waiter_error": waiter_error,
                }),
            );
        }
    }
    resp.insert("session".into(), json!(session));
    resp.insert("changes".into(), json!([]));
    resp.insert("questions".into(), json!([]));
    resp.insert("approvals".into(), json!([]));
    resp.insert("enqueued".into(), json!([]));
    resp.insert("not_enqueued".into(), json!([]));
    resp.insert("enqueue_wait".into(), Value::Null);
    resp.insert("commit".into(), json!({ "made": false, "id": null }));
    resp.insert("validate".into(), Value::Null);
    resp.insert("daemon".into(), daemon_status(dir, &sh_quote(&root), tools));
    resp.insert("error".into(), error);
    Value::Object(resp)
}

/// 頼みを 1 回回す（sakka brief → 順番待ち）。sakka brief が 75 で断ったときは、
/// `busy`（回しているシナリオ・終わる見込み）を入れて、ほかは何もせずに返す。
pub(crate) fn ask(p: &Project, text: &str, mode: EnqueuePolicy, tools: &Tools) -> Value {
    let root = p.path.to_string_lossy().into_owned();
    match TempFile::create("ask", "brief.md", &brief_text(text)) {
        Err(e) => write_round(p, mode, tools, "ask", Err(e), &[]),
        Ok(brief) => {
            let file = brief.file.to_string_lossy().into_owned();
            let args = vec![
                "brief".to_string(),
                "--json".into(),
                "--root".into(),
                root,
                file,
            ];
            write_round(p, mode, tools, "ask", Ok(args), &[])
        }
    }
}

/// Sakka を 1 回呼んで（`sakka_args`。用意に失敗したときは `Err`）、質問・承認待ちが無ければ
/// 足した・変えたシナリオ（`prior` と今回の差分）を順番待ちに入れる。`command` は返事の見出し（ask・answer）。
/// Sakka が 75 で断ったときは、`busy` を入れて、ほかは何もせずに返す。
pub(crate) fn write_round(
    p: &Project,
    mode: EnqueuePolicy,
    tools: &Tools,
    command: &str,
    sakka_args: Result<Vec<String>, String>,
    prior: &[String],
) -> Value {
    let dir = p.path.as_path();
    let root = p.path.to_string_lossy().into_owned();
    let root_q = sh_quote(&root);

    let mut resp = Map::new();
    resp.insert("ok".into(), json!(false));
    resp.insert("command".into(), json!(command));
    resp.insert("project".into(), json!(p.name));
    resp.insert("path".into(), json!(root));
    resp.insert("enqueue_mode".into(), json!(mode.mode.as_str()));
    resp.insert("enqueue_source".into(), json!(mode.source.as_str()));
    let label = match &sakka_args {
        Ok(a) => format!("sakka {}", a.first().map(String::as_str).unwrap_or("")),
        Err(_) => "sakka".to_string(),
    };

    // 1. Sakka を 1 回
    let mut errors: Vec<String> = Vec::new();
    let sakka: Option<(Value, Option<i32>)> = match &sakka_args {
        Err(e) => {
            errors.push(e.clone());
            None
        }
        Ok(args) => {
            let args: Vec<&str> = args.iter().map(String::as_str).collect();
            match run_tool_env(dir, &tools.sakka, &args, &tools.sakka_env) {
                Err(e) => {
                    errors.push(e);
                    None
                }
                Ok(r) if r.code == Some(SAKKA_BUSY) => {
                    let v: Value = serde_json::from_str(r.stdout.trim()).unwrap_or(json!({}));
                    let busy = v
                        .get("busy")
                        .filter(|b| b.is_object())
                        .cloned()
                        .unwrap_or_else(|| json!({}));
                    let why = v
                        .get("error")
                        .and_then(Value::as_str)
                        .map(str::to_string)
                        .unwrap_or_else(|| last_lines(&r.stderr, 3));
                    resp.insert("busy".into(), busy);
                    resp.insert("error".into(), json!(why));
                    return Value::Object(resp);
                }
                Ok(r) => match serde_json::from_str::<Value>(r.stdout.trim()) {
                    Ok(v) if v.is_object() => {
                        if r.code != Some(0) {
                            let why = v
                                .get("error")
                                .and_then(Value::as_str)
                                .map(str::to_string)
                                .unwrap_or_else(|| last_lines(&r.stderr, 3));
                            errors.push(format!(
                                "{label} が終了コード {} で終わりました: {why}",
                                code_text(r.code)
                            ));
                        }
                        Some((v, r.code))
                    }
                    _ => {
                        errors.push(format!(
                            "{label}（終了コード {}）の出力が JSON として読めません: {}",
                            code_text(r.code),
                            first_line(&r.stderr)
                        ));
                        None
                    }
                },
            }
        }
    };

    let empty = json!({});
    let sv = sakka.as_ref().map(|(v, _)| v).unwrap_or(&empty);
    let changes = strs(sv, "changes");
    let approvals = strs(sv, "approvals");
    let session = sv
        .get("session")
        .and_then(Value::as_str)
        .unwrap_or("")
        .to_string();
    let wrote = sakka
        .as_ref()
        .is_some_and(|(v, code)| v.get("ok") == Some(&json!(true)) && *code == Some(0));
    if let Some((v, _)) = &sakka {
        if v.get("ok") != Some(&json!(true)) {
            let errs = v
                .pointer("/validate/errors")
                .and_then(Value::as_u64)
                .unwrap_or(0);
            if errs > 0 {
                errors.push(format!(
                    "台本の形式チェックにエラーが {errs} 件残りました（{label} の ok が false。commit も順番待ちもしていません）"
                ));
            } else if errors.is_empty() {
                errors.push(format!("{label} の ok が false でした（書けなかった）"));
            }
        }
    }

    let questions: Vec<Value> = sv
        .get("questions")
        .and_then(Value::as_array)
        .into_iter()
        .flatten()
        .map(|q| {
            let mut q = q.clone();
            if let Some(o) = q.as_object_mut() {
                let qid = o
                    .get("id")
                    .and_then(Value::as_str)
                    .unwrap_or("")
                    .to_string();
                o.insert(
                    "answer".into(),
                    json!(format!(
                        "gekidan answer {} --id {} --yes|--no|--text <答え> --session {}",
                        sh_quote(&p.name),
                        sh_quote(&qid),
                        sh_quote(&session)
                    )),
                );
            }
            q
        })
        .collect();
    let approvals_out: Vec<Value> = approvals.iter().map(|a| json!(a)).collect();

    // 2. 順番待ちに入れる
    let mut all_changes: Vec<String> = prior.to_vec();
    all_changes.extend(changes.iter().cloned());
    let candidates = scenario_ids(&all_changes);
    let mut enqueued: Vec<String> = Vec::new();
    let mut not_enqueued: Vec<Value> = Vec::new();
    // あとで解ける理由（ペルソナの承認待ち・kantoku が断った）で入れなかった行。入口の待つ役が待つ
    let mut waitable: Vec<String> = Vec::new();
    let enqueue_cmd = |id: &str| format!("kantoku fix --enqueue {} --root {root_q}", sh_quote(id));
    let personas: Vec<String> = approvals
        .iter()
        .map(|a| a.rsplit(' ').next().unwrap_or(a).to_string())
        .collect();
    for id in &candidates {
        let blocked = if !wrote {
            Some(format!(
                "台本が書けなかった（{label} が ok でない）ため入れていません"
            ))
        } else if !questions.is_empty() {
            Some(format!(
                "質問が残っている（{} 件。答えてから入ります）ため入れていません",
                questions.len()
            ))
        } else if !approvals.is_empty() {
            Some(format!(
                "承認待ちのペルソナ（{}）があるため入れていません。人が承認してから入れます",
                personas.join(", ")
            ))
        } else if mode.mode == EnqueueMode::Review {
            Some(review_reason(&p.name, mode.source, &enqueue_cmd(id)))
        } else {
            None
        };
        if let Some(reason) = blocked {
            let approval_wait = wrote
                && questions.is_empty()
                && !approvals.is_empty()
                && mode.mode == EnqueueMode::Now;
            if approval_wait {
                waitable.push(id.clone());
            }
            not_enqueued
                .push(json!({ "scenario": id, "reason": reason, "command": enqueue_cmd(id) }));
            continue;
        }
        match run_tool(
            dir,
            &tools.kantoku,
            &["fix", "--enqueue", id, "--root", &root, "--json"],
        ) {
            Err(e) => not_enqueued
                .push(json!({ "scenario": id, "reason": e, "command": enqueue_cmd(id) })),
            Ok(r) => {
                let v: Option<Value> = serde_json::from_str(r.stdout.trim()).ok();
                let outcome = v
                    .as_ref()
                    .and_then(|v| v.get("outcome"))
                    .and_then(Value::as_str);
                match outcome {
                    Some("added") | Some("already") if r.code == Some(0) => {
                        enqueued.push(id.clone())
                    }
                    _ => {
                        if outcome == Some("refused") {
                            waitable.push(id.clone());
                        }
                        let reasons = v.as_ref().map(|v| strs(v, "reasons")).unwrap_or_default();
                        let why = if !reasons.is_empty() {
                            reasons.join(" / ")
                        } else if !first_line(&r.stderr).is_empty() {
                            first_line(&r.stderr)
                        } else {
                            format!("終了コード {}", code_text(r.code))
                        };
                        not_enqueued.push(json!({
                            "scenario": id,
                            "reason": format!("kantoku が断りました: {why}"),
                            "command": enqueue_cmd(id),
                        }));
                    }
                }
            }
        }
    }

    // 3. デーモンが回しているか
    let daemon = daemon_status(dir, &root_q, tools);

    let ok = wrote && errors.is_empty();
    resp.insert("ok".into(), json!(ok));
    resp.insert("session".into(), json!(session));
    resp.insert("changes".into(), json!(changes));
    if command != "ask" {
        resp.insert("prior_changes".into(), json!(prior));
    }
    resp.insert("questions".into(), Value::Array(questions));
    resp.insert("approvals".into(), Value::Array(approvals_out));
    resp.insert("enqueued".into(), json!(enqueued));
    resp.insert("not_enqueued".into(), Value::Array(not_enqueued));
    resp.insert(enqueue_wait::WAITABLE_KEY.into(), json!(waitable));
    resp.insert(
        "commit".into(),
        sv.get("commit")
            .cloned()
            .unwrap_or(json!({ "made": false, "id": null })),
    );
    resp.insert(
        "validate".into(),
        sv.get("validate").cloned().unwrap_or(Value::Null),
    );
    resp.insert("daemon".into(), daemon);
    resp.insert(
        "error".into(),
        if errors.is_empty() {
            Value::Null
        } else {
            json!(errors.join("; "))
        },
    );
    Value::Object(resp)
}

/// `kantoku auto-fix --json`（いまの様子。何も書き換えない）の `repos` に、そのプロジェクトの場所があるか。
fn daemon_status(dir: &Path, root_q: &str, tools: &Tools) -> Value {
    let enable = format!("kantoku auto-fix --enable --root {root_q}");
    let manual = format!("kantoku fix --root {root_q}");
    let me = fs::canonicalize(dir).unwrap_or_else(|_| dir.to_path_buf());
    let mut error = Value::Null;
    let mut auto_fix = false;
    let mut state = Value::Null;
    match run_tool(dir, &tools.kantoku, &["auto-fix", "--json"]) {
        Err(e) => error = json!(e),
        Ok(r) => match serde_json::from_str::<Value>(r.stdout.trim()) {
            Ok(v) if r.code == Some(0) => {
                for repo in v
                    .get("repos")
                    .and_then(Value::as_array)
                    .into_iter()
                    .flatten()
                {
                    let Some(rr) = repo.get("root").and_then(Value::as_str) else {
                        continue;
                    };
                    let rp = fs::canonicalize(rr).unwrap_or_else(|_| PathBuf::from(rr));
                    if rp == me {
                        auto_fix = true;
                        state = repo.get("state").cloned().unwrap_or(Value::Null);
                    }
                }
            }
            _ => {
                error = json!(format!(
                    "kantoku auto-fix --json（終了コード {}）が読めません: {}",
                    code_text(r.code),
                    first_line(&r.stderr)
                ))
            }
        },
    }
    json!({
        "auto_fix": auto_fix,
        "state": state,
        "enable": enable,
        "run": manual,
        "error": error,
    })
}

fn s<'a>(v: &'a Value, key: &str) -> &'a str {
    v.get(key).and_then(Value::as_str).unwrap_or("")
}

/// 人が読む形。
pub fn render(v: &Value) -> String {
    let mut o = String::new();
    let session = s(v, "session");
    let command = match s(v, "command") {
        "" => "ask",
        c => c,
    };
    o.push_str(&format!(
        "gekidan {command}: {}  {}",
        s(v, "project"),
        s(v, "path")
    ));
    if !session.is_empty() {
        o.push_str(&format!("（問答 {session}）"));
    }
    o.push('\n');
    if let Some(h) = v.get("held").filter(|h| h.is_object()) {
        render_held(
            &mut o,
            h,
            if command == "answer" {
                "答え"
            } else {
                "頼み"
            },
        );
        return o;
    }
    if v.get("ok") != Some(&json!(true)) {
        o.push_str(&format!(
            "書けませんでした: {}\n",
            v.get("error")
                .and_then(Value::as_str)
                .unwrap_or("理由が分かりません")
        ));
    }

    let changes: Vec<&str> = v
        .get("changes")
        .and_then(Value::as_array)
        .map(|a| a.iter().filter_map(Value::as_str).collect())
        .unwrap_or_default();
    let prior: Vec<&str> = v
        .get("prior_changes")
        .and_then(Value::as_array)
        .map(|a| a.iter().filter_map(Value::as_str).collect())
        .unwrap_or_default();
    if !prior.is_empty() {
        o.push_str("この問答の前の回で足した行・変えた行:\n");
        for c in prior {
            o.push_str(&format!("{c}\n"));
        }
    }
    if changes.is_empty() {
        o.push_str("足した行・変えた行: なし\n");
    } else {
        o.push_str("足した行・変えた行:\n");
        for c in changes {
            o.push_str(&format!("{c}\n"));
        }
    }

    let empty = Vec::new();
    let questions = v
        .get("questions")
        .and_then(Value::as_array)
        .unwrap_or(&empty);
    if !questions.is_empty() {
        o.push_str(&format!(
            "質問（{} 件。答えるまで順番待ちには入れません）:\n",
            questions.len()
        ));
        for q in questions {
            let mut line = format!("  [{}] {}", s(q, "id"), s(q, "question"));
            if !s(q, "recommend").is_empty() {
                line.push_str(&format!("（お勧め: {}", s(q, "recommend")));
                if !s(q, "reason").is_empty() {
                    line.push_str(&format!("。理由: {}", s(q, "reason")));
                }
                line.push('）');
            }
            o.push_str(&line);
            o.push('\n');
            o.push_str(&format!("      答える: {}\n", s(q, "answer")));
        }
    }

    let approvals = v
        .get("approvals")
        .and_then(Value::as_array)
        .unwrap_or(&empty);
    if !approvals.is_empty() {
        o.push_str("承認が要るペルソナ（人が自分の端末で打つ。エージェントからは記録できない）:\n");
        for a in approvals.iter().filter_map(Value::as_str) {
            o.push_str(&format!("  cd {} && {a}\n", sh_quote(s(v, "path"))));
        }
    }

    let enqueued = v
        .get("enqueued")
        .and_then(Value::as_array)
        .unwrap_or(&empty);
    if !enqueued.is_empty() {
        o.push_str("修正ループの順番待ちに入れたもの（入った理由: 作る）:\n");
        for id in enqueued.iter().filter_map(Value::as_str) {
            o.push_str(&format!("  {id} を順番待ちに入れました\n"));
        }
    }
    let not = v
        .get("not_enqueued")
        .and_then(Value::as_array)
        .unwrap_or(&empty);
    if !not.is_empty() {
        o.push_str("順番待ちに入れなかったもの:\n");
        for n in not {
            o.push_str(&format!("  {} — {}\n", s(n, "scenario"), s(n, "reason")));
        }
    }
    let waits: Vec<&str> = v
        .pointer("/enqueue_wait/scenarios")
        .and_then(Value::as_array)
        .map(|a| a.iter().filter_map(Value::as_str).collect())
        .unwrap_or_default();
    if !waits.is_empty() {
        let w = &v["enqueue_wait"];
        let pid = match w.get("waiter_pid").and_then(Value::as_u64) {
            Some(pid) => format!("待つ役 pid {pid}"),
            None => "待つ役は gekidan status を打つと起こし直す".to_string(),
        };
        o.push_str(&format!(
            "承認や依存先が済むのを入口の待つ役が待つもの（{} まで。承認は人が自分の端末で打つ）:\n",
            s(w, "until")
        ));
        for id in waits {
            o.push_str(&format!(
                "  {id} — 入れられるようになったら入口が入れる（{pid}）\n"
            ));
        }
    }
    if enqueued.is_empty() && not.is_empty() {
        o.push_str("順番待ち: 足した・変えたシナリオが無いので、何も入れていません\n");
    }

    let d = &v["daemon"];
    if d.get("auto_fix") == Some(&json!(true)) {
        o.push_str(&format!(
            "デーモン: このプロジェクトの順番待ちを回しています（{}）\n",
            d.get("state")
                .and_then(Value::as_str)
                .unwrap_or("様子は kantoku auto-fix で見る")
        ));
    } else {
        o.push_str(&format!(
            "デーモン: このプロジェクトは回していません。デーモンに回させるなら {}、手で回すなら {}\n",
            s(d, "enable"),
            s(d, "run")
        ));
    }
    if let Some(e) = d.get("error").and_then(Value::as_str) {
        o.push_str(&format!("  （デーモンの様子が読めませんでした: {e}）\n"));
    }
    if let Some(c) = v.pointer("/commit/id").and_then(Value::as_str) {
        o.push_str(&format!("台本の commit: {c}\n"));
    }
    o
}

fn render_held(o: &mut String, h: &Value, what: &str) {
    let or_unknown = |k: &str| {
        let x = s(h, k);
        if x.is_empty() {
            "（不明）".to_string()
        } else {
            x.to_string()
        }
    };
    o.push_str(&format!(
        "デーモンが修正ループを回しているので、{what}を預かりました（預かり {}）。\n",
        s(h, "id")
    ));
    o.push_str(&format!(
        "  回しているシナリオ: {}\n",
        or_unknown("scenario")
    ));
    o.push_str(&format!(
        "  書き始める見込み: {}（修正ループが終わったら、待つ役が Sakka に書かせて順番待ちに入れます）\n",
        or_unknown("ends_by")
    ));
    match h.get("waiter_pid").and_then(Value::as_u64) {
        Some(pid) => o.push_str(&format!("  待つ役: pid {pid}\n")),
        None => {
            let why = s(h, "waiter_error");
            o.push_str(&format!(
                "  待つ役: 起こせませんでした{}。gekidan status を打つと起こし直します\n",
                if why.is_empty() {
                    String::new()
                } else {
                    format!("（{why}）")
                }
            ));
        }
    }
    o.push_str(&format!("  預かりの置き場: {}\n", s(h, "file")));
    o.push_str(&format!(
        "  預かっている{what}は gekidan status で見られます\n"
    ));
}

/// コマンドの入口。終了コードを返す（0: 回して書けた・預かった、1: 回したが書けなかった、2: 断った）。
pub fn cmd(args: &[String]) -> Result<u8, String> {
    // 断るのは中から呼ばれた印があるときだけ。目印 DAIHON_AGENT だけ（秘書など）は受け付ける。
    let mark = std::env::var(INSIDE_RUN_ENV).ok();
    let wants_help = args.iter().any(|a| a == "-h" || a == "--help");
    // 中から呼ばれた印があれば、引数の形によらず断る（何も読まず、どの道具も呼ばない）。
    if let (Some(why), false) = (mark_refusal(mark.as_deref()), wants_help) {
        if args.iter().any(|a| a == "--json") {
            let v = json!({ "ok": false, "error": why, "enqueued": [], "not_enqueued": [] });
            println!(
                "{}",
                serde_json::to_string_pretty(&v).expect("JSON にできる")
            );
        }
        eprintln!("gekidan ask: {why}");
        return Ok(2);
    }
    let Some(a) = parse_args(args)? else {
        print!("{ASK_HELP}");
        return Ok(0);
    };
    // 目印の確かめは、登録の置き場を読むより先（どの道具も、どのファイルも触らない）。
    let result = match mark_refusal(mark.as_deref()) {
        Some(why) => Err(Refusal(why)),
        None => match registry::home_dir().and_then(|h| Ok((registry::load()?, h))) {
            Err(e) => Err(Refusal(e)),
            Ok((projects, home)) => run(&a, mark.as_deref(), &home, &projects, &Tools::default()),
        },
    };
    match result {
        Err(Refusal(why)) => {
            if a.json {
                let v = json!({ "ok": false, "project": a.project, "error": why, "enqueued": [], "not_enqueued": [] });
                println!(
                    "{}",
                    serde_json::to_string_pretty(&v).expect("JSON にできる")
                );
            }
            eprintln!("gekidan ask: {why}");
            Ok(2)
        }
        Ok(v) => {
            if a.json {
                println!(
                    "{}",
                    serde_json::to_string_pretty(&v).expect("JSON にできる")
                );
            } else {
                print!("{}", render(&v));
            }
            Ok(if v.get("ok") == Some(&json!(true)) {
                0
            } else {
                1
            })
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
    fn spawn_retries_only_text_file_busy_with_a_limit() {
        use std::os::unix::process::ExitStatusExt;
        let ok = || {
            Ok(std::process::Output {
                status: std::process::ExitStatus::from_raw(0),
                stdout: b"ok".to_vec(),
                stderr: Vec::new(),
            })
        };
        // 2 回 ETXTBSY のあと起動できれば、3 回目の結果を返す。
        let mut calls = 0;
        let out = retrying_busy(|| {
            calls += 1;
            if calls <= 2 {
                Err(std::io::Error::from_raw_os_error(ETXTBSY))
            } else {
                ok()
            }
        })
        .unwrap();
        assert_eq!(calls, 3);
        assert_eq!(out.stdout, b"ok");
        // ETXTBSY 以外の失敗は、やり直さない。
        let mut calls = 0;
        let e = retrying_busy::<std::process::Output>(|| {
            calls += 1;
            Err(std::io::Error::from(ErrorKind::NotFound))
        })
        .unwrap_err();
        assert_eq!(calls, 1);
        assert_eq!(e.kind(), ErrorKind::NotFound);
    }

    #[test]
    fn args_take_text_file_or_stdin() {
        let a = parse_args(&strings(&["app", "やりたい", "--json"]))
            .unwrap()
            .unwrap();
        assert_eq!(a.text, TextSource::Arg("やりたい".into()));
        assert!(a.json);
        let a = parse_args(&strings(&["app", "--file", "x.txt"]))
            .unwrap()
            .unwrap();
        assert_eq!(a.text, TextSource::File("x.txt".into()));
        let a = parse_args(&strings(&["app", "-"])).unwrap().unwrap();
        assert_eq!(a.text, TextSource::Stdin);
        assert!(parse_args(&strings(&["app"])).is_err());
        assert!(parse_args(&strings(&["app", "a", "b"])).is_err());
        assert!(parse_args(&strings(&["app", "a", "--file", "x"])).is_err());
        assert!(parse_args(&strings(&["--help"])).unwrap().is_none());
    }

    #[test]
    fn scenario_ids_pick_added_and_changed_rows_only() {
        let c = strings(&[
            "+ session-rename [P3] @solo-dev: セッションの名前を後から変える",
            "~ session-list: 詳細（要件と手順）を書いた",
            "~ session-list: チェック追加 s1-c2",
            "+ ペルソナ @night-dev",
            "~ ペルソナ @solo-dev: 中身が変わった（承認し直す）",
            "+ 先行調査 spike:x",
            "- old [P2]: 消えた（一覧から消えた）",
            "- gone → 見送り: 要らない",
            "+ back [P1]（見送りから戻した）",
        ]);
        assert_eq!(
            scenario_ids(&c),
            strings(&["session-rename", "session-list", "back"])
        );
    }

    #[test]
    fn the_marker_refuses_whatever_its_value() {
        let why = mark_refusal(Some("caller-x")).unwrap();
        #[rustfmt::skip]
        assert!(why.contains("GEKIDAN_INSIDE_RUN") && why.contains("中から"), "{why}");
        assert!(mark_refusal(Some("  ")).is_none());
        assert!(mark_refusal(Some("")).is_none());
        assert!(mark_refusal(None).is_none());
    }

    #[test]
    fn the_brief_has_the_heading_and_asks_for_detail() {
        let b = brief_text("名前を変えたい x-1\n");
        assert!(b
            .lines()
            .any(|l| l.starts_with("## ") && l.contains("やってほしいこと")));
        assert!(b.contains("x-1") && b.contains("詳細"));
    }

    fn tmp(name: &str) -> PathBuf {
        let d = std::env::temp_dir().join(format!(
            "gekidan-ask-test-{name}-{}-{}",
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
    fn config_switches_between_now_and_review() {
        let d = tmp("config");
        let m = |d: &Path| resolve_mode(d, "app").map(|p| (p.mode, p.source));
        assert_eq!(load_mode(&d).unwrap(), EnqueueMode::Now);
        assert_eq!(m(&d).unwrap(), (EnqueueMode::Now, EnqueueSource::Default));
        fs::write(d.join(CONFIG_FILE), r#"{"enqueue":"review"}"#).unwrap();
        assert_eq!(load_mode(&d).unwrap(), EnqueueMode::Review);
        assert_eq!(m(&d).unwrap(), (EnqueueMode::Review, EnqueueSource::Config));
        fs::write(d.join(CONFIG_FILE), r#"{"enqueue":"now"}"#).unwrap();
        assert_eq!(load_mode(&d).unwrap(), EnqueueMode::Now);
        assert_eq!(m(&d).unwrap(), (EnqueueMode::Now, EnqueueSource::Config));
        fs::write(d.join(CONFIG_FILE), r#"{"enqueue":"later"}"#).unwrap();
        assert!(load_mode(&d).is_err());
        assert!(m(&d).is_err());
        let _ = fs::remove_dir_all(&d);
    }

    #[test]
    fn project_setting_comes_before_config() {
        let d = tmp("project-mode");
        fs::write(d.join(CONFIG_FILE), r#"{"enqueue":"review"}"#).unwrap();
        fs::write(
            d.join("projects.json"),
            r#"{"projects":[{"name":"app","path":"/x","enqueue":"now"},{"name":"b","path":"/y"}]}"#,
        )
        .unwrap();
        let m = |n: &str| resolve_mode(&d, n).map(|p| (p.mode, p.source)).unwrap();
        assert_eq!(m("app"), (EnqueueMode::Now, EnqueueSource::Project));
        assert_eq!(m("b"), (EnqueueMode::Review, EnqueueSource::Config));
        fs::write(d.join(CONFIG_FILE), "{}").unwrap();
        fs::write(
            d.join("projects.json"),
            r#"{"projects":[{"name":"app","path":"/x","enqueue":"review"}]}"#,
        )
        .unwrap();
        assert_eq!(m("app"), (EnqueueMode::Review, EnqueueSource::Project));
        let r = review_reason(
            "app",
            EnqueueSource::Project,
            "kantoku fix --enqueue a --root /x",
        );
        assert!(r.contains("gekidan project set app --enqueue now"), "{r}");
        assert!(r.contains("kantoku fix --enqueue a --root /x"), "{r}");
        let _ = fs::remove_dir_all(&d);
    }

    /// 偽の sakka（決めた JSON を出す）と偽の kantoku（呼ばれた引数を残す）で回す。
    fn fake_tools(d: &Path, sakka_json: &str, sakka_code: i32) -> Tools {
        let sakka = d.join("sakka");
        fs::write(
            &sakka,
            format!(
                "#!/bin/sh\necho \"$@\" >> '{log}'\ncat <<'EOF'\n{sakka_json}\nEOF\nexit {sakka_code}\n",
                log = d.join("sakka.log").display()
            ),
        )
        .unwrap();
        let kantoku = d.join("kantoku");
        fs::write(
            &kantoku,
            format!(
                "#!/bin/sh\necho \"$@\" >> '{log}'\n\
                 case \"$1 $2\" in\n\
                 'fix --enqueue') if [ \"$3\" = blocked ]; then echo '{{\"outcome\":\"refused\",\"scenario\":\"blocked\",\"reasons\":[\"依存の session-handoff が通っていない\"]}}'; exit 2; fi\n\
                   echo \"{{\\\"outcome\\\":\\\"added\\\",\\\"scenario\\\":\\\"$3\\\"}}\";;\n\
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

    fn args(text: &str) -> AskArgs {
        AskArgs {
            project: "app".into(),
            text: TextSource::Arg(text.into()),
            json: true,
        }
    }

    #[test]
    fn a_clean_brief_enqueues_added_scenarios() {
        let d = tmp("clean");
        let tools = fake_tools(
            &d,
            r#"{"ok":true,"changes":["+ session-rename [P3] @solo-dev: 名前","+ blocked [P3]: 依存あり"],"questions":[],"approvals":[],"commit":{"made":true,"id":"abc"},"session":"s-1"}"#,
            0,
        );
        let p = project(&d);
        let v = run(&args("名前を変えたい"), None, &d, &[p], &tools).unwrap();
        assert_eq!(v["ok"], json!(true));
        assert_eq!(v["enqueued"], json!(["session-rename"]));
        assert_eq!(v["not_enqueued"][0]["scenario"], json!("blocked"));
        assert!(v["not_enqueued"][0]["reason"]
            .as_str()
            .unwrap()
            .contains("session-handoff"));
        assert_eq!(v["daemon"]["auto_fix"], json!(false));
        // kantoku が断った行は、入口の待つ役が待つ（内向きの印は返事に出さない）
        assert_eq!(v["enqueue_wait"]["scenarios"], json!(["blocked"]));
        assert!(v.get(enqueue_wait::WAITABLE_KEY).is_none());
        assert_eq!(enqueue_wait::list(&d, "app").len(), 1);
        let text = render(&v);
        assert!(text
            .lines()
            .any(|l| l.contains("blocked") && l.contains("入れられるようになったら入口が入れる")));
        assert!(text.contains("+ session-rename"));
        assert!(text.contains("kantoku auto-fix --enable"));
        // 依頼のファイルは一時フォルダに置き、プロジェクトの中には何も置かない
        assert_eq!(fs::read_dir(d.join("app")).unwrap().count(), 0);
        let _ = fs::remove_dir_all(&d);
    }

    #[test]
    fn questions_approvals_and_review_keep_scenarios_out() {
        let d = tmp("hold");
        let p = project(&d);
        let tools = fake_tools(
            &d,
            r#"{"ok":true,"changes":["+ a [P3]: x"],"questions":[{"id":"q1","question":"絞りますか？","recommend":"はい","reason":"r"}],"approvals":[],"session":"s-9"}"#,
            0,
        );
        let v = run(&args("x"), None, &d, std::slice::from_ref(&p), &tools).unwrap();
        assert_eq!(v["enqueued"], json!([]));
        assert!(v["not_enqueued"][0]["reason"]
            .as_str()
            .unwrap()
            .contains("質問"));
        assert!(render(&v).contains("gekidan answer app --id q1"));
        // 質問が残って入れなかった行は待たない
        assert_eq!(v["enqueue_wait"], Value::Null);
        assert!(
            !d.join("kantoku.log").exists()
                || !fs::read_to_string(d.join("kantoku.log"))
                    .unwrap()
                    .contains("--enqueue")
        );

        let tools = fake_tools(
            &d,
            r#"{"ok":true,"changes":["+ ペルソナ @night-dev","+ b [P2] @night-dev: y"],"questions":[],"approvals":["daihon approve persona night-dev"],"session":"s-2"}"#,
            0,
        );
        let v = run(&args("y"), None, &d, std::slice::from_ref(&p), &tools).unwrap();
        assert_eq!(v["enqueued"], json!([]));
        assert_eq!(v["not_enqueued"][0]["scenario"], json!("b"));
        assert!(v["not_enqueued"][0]["reason"]
            .as_str()
            .unwrap()
            .contains("night-dev"));
        // 承認待ちで入れなかった行は待つ
        assert_eq!(v["enqueue_wait"]["scenarios"], json!(["b"]));

        fs::write(d.join(CONFIG_FILE), r#"{"enqueue":"review"}"#).unwrap();
        let tools = fake_tools(
            &d,
            r#"{"ok":true,"changes":["+ c [P3]: z"],"questions":[],"approvals":[],"session":"s-3"}"#,
            0,
        );
        let v = run(&args("z"), None, &d, std::slice::from_ref(&p), &tools).unwrap();
        assert_eq!(v["enqueued"], json!([]));
        let reason = v["not_enqueued"][0]["reason"].as_str().unwrap();
        assert!(reason.contains("読んで") && reason.contains("kantoku fix --enqueue c"));
        assert_eq!(v["enqueue_wait"], Value::Null);
        // 読んでから入れる設定の回は、承認待ちがあっても待たない
        let tools = fake_tools(
            &d,
            r#"{"ok":true,"changes":["+ e [P2] @night-dev: w"],"questions":[],"approvals":["daihon approve persona night-dev"],"session":"s-5"}"#,
            0,
        );
        let v = run(&args("w"), None, &d, std::slice::from_ref(&p), &tools).unwrap();
        assert_eq!(v["enqueue_wait"], Value::Null);
        assert!(!enqueue_wait::list(&d, "app")
            .iter()
            .any(|r| r.scenario == "e"));
        let _ = fs::remove_dir_all(&d);
    }

    #[test]
    fn a_failed_brief_is_not_ok_and_enqueues_nothing() {
        let d = tmp("broken");
        let p = project(&d);
        let tools = fake_tools(
            &d,
            r#"{"ok":false,"validate":{"errors":1,"warnings":0},"changes":["+ broken: x"],"questions":[],"approvals":[],"session":"s-4"}"#,
            1,
        );
        let v = run(&args("x"), None, &d, &[p], &tools).unwrap();
        assert_eq!(v["ok"], json!(false));
        assert_eq!(v["enqueued"], json!([]));
        let log = fs::read_to_string(d.join("kantoku.log")).unwrap_or_default();
        assert!(!log.contains("--enqueue"));
        let _ = fs::remove_dir_all(&d);
    }

    #[test]
    fn a_busy_daemon_holds_the_ask_instead_of_failing() {
        let d = tmp("busy");
        let p = project(&d);
        let tools = fake_tools(
            &d,
            r#"{"ok":false,"busy":{"scenario":"session-handoff","ends_by":"2026-12-06T23:59:00+09:00","started_at":"2026-12-06T23:00:00+09:00","pid":1},"error":"回しています"}"#,
            SAKKA_BUSY,
        );
        let v = run(
            &args("名前を変えたい h-1\n詳しく"),
            None,
            &d,
            std::slice::from_ref(&p),
            &tools,
        )
        .unwrap();
        assert_eq!(v["ok"], json!(true));
        assert_eq!(v["enqueued"], json!([]));
        assert_eq!(v["held"]["scenario"], json!("session-handoff"));
        assert!(v["held"]["ends_by"].as_str().unwrap().contains("23:59"));
        let id = v["held"]["id"].as_str().unwrap();
        assert!(!id.is_empty());
        let held = hold::list(&d, "app");
        assert_eq!(held.len(), 1);
        assert_eq!(held[0].id, id);
        assert_eq!(
            held[0].status_json()["summary"],
            json!("名前を変えたい h-1")
        );
        let text = render(&v);
        assert!(
            text.contains("預か") && text.contains("session-handoff") && text.contains("23:59")
        );
        // 順番待ちには何も入れない
        let log = fs::read_to_string(d.join("kantoku.log")).unwrap_or_default();
        assert!(!log.contains("--enqueue"));
        // プロジェクトの中には何も置かない
        assert_eq!(fs::read_dir(d.join("app")).unwrap().count(), 0);
        let _ = fs::remove_dir_all(&d);
    }

    #[test]
    fn refusals_call_no_tool() {
        let d = tmp("refuse");
        let p = project(&d);
        let tools = fake_tools(&d, "{}", 0);
        let e = run(
            &args("x"),
            Some("kantoku-fix"),
            &d,
            std::slice::from_ref(&p),
            &tools,
        )
        .unwrap_err();
        assert!(e.0.contains("GEKIDAN_INSIDE_RUN"));
        let mut a = args("x");
        a.project = "nope".into();
        assert!(run(&a, None, &d, std::slice::from_ref(&p), &tools)
            .unwrap_err()
            .0
            .contains("nope"));
        assert!(run(&args("  "), None, &d, std::slice::from_ref(&p), &tools).is_err());
        assert!(!d.join("sakka.log").exists() && !d.join("kantoku.log").exists());
        let _ = fs::remove_dir_all(&d);
    }
}
