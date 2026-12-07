//! 答えの記録: `gekidan answer` が答えるたびに、登録の置き場に 1 つずつ残す。
//!
//! 置き場は `<登録の置き場>/answered/<プロジェクトの名前>.jsonl`（1 行に 1 つ）。1 つずつ、プロジェクト・問答の id・
//! 質問の id・問い・答え（`yes`・`no`・`other` と、`other` のときの文）・答えた側（`owner`＝本人／`proxy`＝代理）・
//! 目印の値（目印があったときだけ）・日時を持つ。
//! `gekidan status` は、このうち代理の答え（`proxy`）の直近のものを「代理が答えた質問」として出す
//! （日数は `<登録の置き場>/config.json` の `"proxy_answer_days"`。既定は 7 日。仮決め）。
//! プロジェクトの中には何も置かず、台本のファイルは読み書きしない。

use crate::hold;
use crate::status::sh_quote;
use crate::timeutil;
use serde_json::{json, Value};
use std::fs;
use std::io::Write;
use std::path::{Path, PathBuf};

/// 記録の置き場（登録の置き場の中）。
pub const ANSWERED_DIR: &str = "answered";
/// 「代理が答えた質問」に出す日数の既定（仮決め）。
pub const PROXY_ANSWER_DAYS: i64 = 7;
/// 日数を変える設定のキー（`<登録の置き場>/config.json`）。
pub const PROXY_DAYS_KEY: &str = "proxy_answer_days";

fn file(home: &Path, project: &str) -> PathBuf {
    home.join(ANSWERED_DIR)
        .join(format!("{}.jsonl", hold::dir_name(project)))
}

/// 答えのファイルの中身（`answers` の配列）と、残っていた質問から、記録を作る。
pub fn entries(
    project: &str,
    session: &str,
    answers: &Value,
    questions: &[Value],
    mark: Option<&str>,
    at: &str,
) -> Vec<Value> {
    answers
        .get("answers")
        .and_then(Value::as_array)
        .into_iter()
        .flatten()
        .map(|a| {
            let id = a.get("id").and_then(Value::as_str).unwrap_or("");
            let asked = questions
                .iter()
                .find(|q| q.get("id").and_then(Value::as_str) == Some(id));
            let question = asked
                .and_then(|q| q.get("question"))
                .and_then(Value::as_str)
                .unwrap_or("");
            // 答える前に残っていた質問のお勧めと選択肢を写す（無い質問は空）
            let recommend = asked
                .and_then(|q| q.get("recommend"))
                .and_then(Value::as_str)
                .unwrap_or("");
            let choices: Vec<&str> = asked
                .and_then(|q| q.get("choices"))
                .and_then(Value::as_array)
                .into_iter()
                .flatten()
                .filter_map(Value::as_str)
                .collect();
            let mut e = json!({
                "project": project,
                "session": session,
                "id": id,
                "question": question,
                "recommend": recommend,
                "choices": choices,
                "answer": a.get("answer").and_then(Value::as_str).unwrap_or(""),
                "text": a.get("text").and_then(Value::as_str).unwrap_or(""),
                "by": a.get("by").and_then(Value::as_str).unwrap_or("owner"),
                "at": at,
            });
            if let (Some(m), Some(o)) = (mark, e.as_object_mut()) {
                o.insert("agent".into(), json!(m));
            }
            e
        })
        .collect()
}

/// 記録に足す。書けなくても止めない（答えは Sakka に渡っている）。書けなかった理由を返す。
pub fn append(home: &Path, project: &str, items: &[Value]) -> Result<(), String> {
    if items.is_empty() {
        return Ok(());
    }
    let f = file(home, project);
    if let Some(dir) = f.parent() {
        fs::create_dir_all(dir).map_err(|e| format!("{} を作れません: {e}", dir.display()))?;
    }
    let mut text = String::new();
    for it in items {
        text.push_str(&serde_json::to_string(it).expect("JSON にできる"));
        text.push('\n');
    }
    fs::OpenOptions::new()
        .create(true)
        .append(true)
        .open(&f)
        .and_then(|mut h| h.write_all(text.as_bytes()))
        .map_err(|e| format!("答えの記録 {} に書けません: {e}", f.display()))
}

/// そのプロジェクトの記録（古い順）。読めない行は飛ばす。
pub fn load(home: &Path, project: &str) -> Vec<Value> {
    let Ok(text) = fs::read_to_string(file(home, project)) else {
        return Vec::new();
    };
    text.lines()
        .filter_map(|l| serde_json::from_str::<Value>(l).ok())
        .filter(Value::is_object)
        .collect()
}

/// 「代理が答えた質問」に出す日数（設定が無い・読めなければ既定）。
pub fn proxy_days(home: &Path) -> i64 {
    fs::read_to_string(home.join(crate::ask::CONFIG_FILE))
        .ok()
        .and_then(|t| serde_json::from_str::<Value>(&t).ok())
        .and_then(|v| v.get(PROXY_DAYS_KEY).and_then(Value::as_i64))
        .filter(|d| *d > 0)
        .unwrap_or(PROXY_ANSWER_DAYS)
}

/// 記録に残したお勧め（無い・空なら None。お勧めを残していない前の記録も None）。
fn recommend_of(e: &Value) -> Option<&str> {
    e.get("recommend")
        .and_then(Value::as_str)
        .map(str::trim)
        .filter(|r| !r.is_empty())
}

/// 人が読む答え（選んだ中身）。`yes` でお勧めがあればお勧めの文、`no` でお勧めがあれば
/// `いいえ（お勧め: …）`、文で答えたならその文。お勧めが無ければ `はい`・`いいえ`。
pub fn answer_text(e: &Value) -> String {
    let s = |k: &str| e.get(k).and_then(Value::as_str).unwrap_or("").to_string();
    match (s("answer").as_str(), recommend_of(e)) {
        ("yes", Some(r)) => format!("{r}（お勧めどおり）"),
        ("yes", None) => "はい".into(),
        ("no", Some(r)) => format!("いいえ（お勧め: {r}）"),
        ("no", None) => "いいえ".into(),
        _ => s("text"),
    }
}

/// `gekidan status` の `proxy_answers`（代理の答えのうち直近 `days` 日のもの。新しい順）。
pub fn proxy_answers(home: &Path, project: &str, now_unix: i64, days: i64) -> Vec<Value> {
    let since = now_unix - days * 86400;
    let mut out: Vec<Value> = load(home, project)
        .into_iter()
        .filter(|e| e.get("by").and_then(Value::as_str) == Some("proxy"))
        .filter(|e| {
            e.get("at")
                .and_then(Value::as_str)
                .and_then(timeutil::parse_rfc3339)
                .is_some_and(|t| t >= since)
        })
        .map(|e| {
            let s = |k: &str| e.get(k).and_then(Value::as_str).unwrap_or("").to_string();
            let answer = answer_text(&e);
            let who = match e.get("agent").and_then(Value::as_str) {
                Some(m) => format!("代理（目印 {m}）"),
                None => "代理".into(),
            };
            let ask = format!(
                "質問「{}」への{who}の答え「{answer}」を直したい: <直した答え>",
                s("question")
            );
            json!({
                "session": s("session"),
                "id": s("id"),
                "summary": s("question"),
                "answer": answer,
                "recommend": recommend_of(&e),
                "choices": e
                    .get("choices")
                    .and_then(Value::as_array)
                    .cloned()
                    .unwrap_or_default(),
                "agent": e.get("agent").and_then(Value::as_str),
                "at": s("at"),
                "next": format!("gekidan ask {} {}", sh_quote(project), sh_quote(&ask)),
            })
        })
        .collect();
    // 新しい順（同じ日時なら後に答えたほう）
    out.reverse();
    out.sort_by_key(|e| {
        std::cmp::Reverse(
            e.get("at")
                .and_then(Value::as_str)
                .and_then(timeutil::parse_rfc3339)
                .unwrap_or(0),
        )
    });
    out
}

#[cfg(test)]
mod tests {
    use super::*;

    fn home(name: &str) -> PathBuf {
        std::env::temp_dir().join(format!(
            "gekidan-answered-test-{name}-{}-{}",
            std::process::id(),
            std::time::SystemTime::now()
                .duration_since(std::time::UNIX_EPOCH)
                .unwrap()
                .as_nanos()
        ))
    }

    #[test]
    fn only_recent_proxy_answers_are_listed() {
        let h = home("proxy");
        let qs = vec![json!({"id": "q1", "question": "絞りますか？"})];
        let now = timeutil::parse_rfc3339("2026-12-07T00:00:00Z").unwrap();
        let at = timeutil::rfc3339_utc(now);
        let old = timeutil::rfc3339_utc(now - 8 * 86400);
        let a =
            |by: &str| json!({"answers": [{"id": "q1", "answer": "yes", "text": "", "by": by}]});
        append(
            &h,
            "app",
            &entries("app", "s-1", &a("proxy"), &qs, Some("secretary-x"), &at),
        )
        .unwrap();
        append(
            &h,
            "app",
            &entries("app", "s-2", &a("owner"), &qs, None, &at),
        )
        .unwrap();
        append(
            &h,
            "app",
            &entries("app", "s-3", &a("proxy"), &qs, None, &old),
        )
        .unwrap();
        let all = load(&h, "app");
        assert_eq!(all.len(), 3);
        assert_eq!(all[0]["agent"], json!("secretary-x"));
        assert!(all[1].get("agent").is_none());
        let pa = proxy_answers(&h, "app", now, proxy_days(&h));
        assert_eq!(pa.len(), 1, "{pa:?}");
        assert_eq!(pa[0]["summary"], json!("絞りますか？"));
        assert_eq!(pa[0]["answer"], json!("はい"));
        assert_eq!(pa[0]["agent"], json!("secretary-x"));
        assert!(pa[0]["next"]
            .as_str()
            .unwrap()
            .starts_with("gekidan ask app '"));
        // 日数を延ばすと、古い代理の答えも出る（本人の答えは出ない）
        let pa = proxy_answers(&h, "app", now, 10);
        assert_eq!(pa.len(), 2);
        assert_eq!(pa[1]["agent"], Value::Null);
        assert!(proxy_answers(&h, "other", now, 7).is_empty());
        let _ = fs::remove_dir_all(&h);
    }

    #[test]
    fn proxy_answers_show_the_chosen_content() {
        let h = home("choice");
        let qs = vec![
            json!({"id": "q1", "question": "絞りますか？", "choices": ["英数字だけ", "何でも"], "recommend": "英数字だけ"}),
            json!({"id": "q2", "question": "古い名前も？", "choices": ["出さない", "出す"], "recommend": "出さない"}),
            json!({"id": "q3", "question": "記録は？", "recommend": "残さない"}),
            json!({"id": "q4", "question": "知らせますか？"}),
        ];
        let now = timeutil::parse_rfc3339("2026-12-07T00:00:00Z").unwrap();
        let at = timeutil::rfc3339_utc(now);
        let a = json!({"answers": [
            {"id": "q1", "answer": "yes", "by": "proxy"},
            {"id": "q2", "answer": "no", "by": "proxy"},
            {"id": "q3", "answer": "other", "text": "直近 3 回だけ", "by": "proxy"},
            {"id": "q4", "answer": "yes", "by": "proxy"},
        ]});
        append(&h, "app", &entries("app", "s-1", &a, &qs, None, &at)).unwrap();
        // お勧めを残していない前の記録は、今までどおり「はい」
        let old = json!({"project": "app", "session": "s-0", "id": "q9", "question": "前の？",
            "answer": "yes", "text": "", "by": "proxy", "at": at});
        append(&h, "app", &[old]).unwrap();
        let pa = proxy_answers(&h, "app", now, 7);
        let el = |q: &str| pa.iter().find(|e| e["summary"] == json!(q)).unwrap().clone();
        let q1 = el("絞りますか？");
        assert_eq!(q1["answer"], json!("英数字だけ（お勧めどおり）"));
        assert_eq!(q1["recommend"], json!("英数字だけ"));
        assert_eq!(q1["choices"], json!(["英数字だけ", "何でも"]));
        assert!(q1["next"].as_str().unwrap().contains("英数字だけ"));
        assert_eq!(el("古い名前も？")["answer"], json!("いいえ（お勧め: 出さない）"));
        assert_eq!(el("記録は？")["answer"], json!("直近 3 回だけ"));
        let q4 = el("知らせますか？");
        assert_eq!(q4["answer"], json!("はい"));
        assert_eq!(q4["recommend"], Value::Null);
        assert_eq!(q4["choices"], json!([]));
        let q9 = el("前の？");
        assert_eq!(q9["answer"], json!("はい"));
        assert_eq!(q9["choices"], json!([]));
        let _ = fs::remove_dir_all(&h);
    }
}
