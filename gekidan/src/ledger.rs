//! 問答ごとの差分の控え: `gekidan ask`・`gekidan answer` の回で足した・変えた行を、問答の id ごとに貯める。
//!
//! `sakka sessions --json` の `changes` は、その問答の最後の回の差分だけになる（答えるたびに上書きされる）。
//! 質問 → 答え（また質問）→ 答え、と続いたときも、最初の回で足したシナリオを順番待ちに入れられるように、
//! 入口が自分の置き場 `<登録の置き場>/sessions/<プロジェクトの名前>/<問答の id>.json` に控える。
//! プロジェクトの中には何も置かず、台本のファイルは読み書きしない。

use crate::hold;
use serde_json::{json, Value};
use std::fs;
use std::path::{Path, PathBuf};

/// 控えの置き場（登録の置き場の中）。
pub const LEDGER_DIR: &str = "sessions";

/// 問答の id がファイル名に使える形か（英数字・`-`・`_`・`.`、`.` で始まらない）。
fn safe_session(session: &str) -> bool {
    !session.is_empty()
        && !session.starts_with('.')
        && session
            .chars()
            .all(|c| c.is_ascii_alphanumeric() || matches!(c, '-' | '_' | '.'))
}

fn file(home: &Path, project: &str, session: &str) -> Option<PathBuf> {
    safe_session(session).then(|| {
        home.join(LEDGER_DIR)
            .join(hold::dir_name(project))
            .join(format!("{session}.json"))
    })
}

/// その問答で、これまでの回に足した・変えた行（控えが無ければ空）。
pub fn load(home: &Path, project: &str, session: &str) -> Vec<String> {
    let Some(f) = file(home, project, session) else {
        return Vec::new();
    };
    let Ok(text) = fs::read_to_string(f) else {
        return Vec::new();
    };
    serde_json::from_str::<Value>(&text)
        .ok()
        .and_then(|v| v.get("changes").cloned())
        .and_then(|c| c.as_array().cloned())
        .unwrap_or_default()
        .iter()
        .filter_map(Value::as_str)
        .map(str::to_string)
        .collect()
}

/// その問答の控えがあるか（入口の ask・answer を通った問答か）。
pub fn exists(home: &Path, project: &str, session: &str) -> bool {
    file(home, project, session).is_some_and(|f| f.is_file())
}

/// 行を控えに足す（同じ行は 1 回だけ）。書けなくても止めない（控えは補い）。
pub fn record(home: &Path, project: &str, session: &str, lines: &[String]) {
    let Some(f) = file(home, project, session) else {
        return;
    };
    let mut all = load(home, project, session);
    let before = all.len();
    for l in lines {
        if !all.contains(l) {
            all.push(l.clone());
        }
    }
    if all.len() == before && f.exists() {
        return;
    }
    let _ = hold::write_json_atomic(&f, &json!({ "session": session, "changes": all }));
}

/// `ask`・`answer` の返事（`session`・`changes`・`prior_changes`）を控えに足す。
pub fn record_round(home: &Path, project: &str, v: &Value) {
    let session = v.get("session").and_then(Value::as_str).unwrap_or("");
    let mut lines: Vec<String> = Vec::new();
    for key in ["prior_changes", "changes"] {
        lines.extend(
            v.get(key)
                .and_then(Value::as_array)
                .into_iter()
                .flatten()
                .filter_map(Value::as_str)
                .map(str::to_string),
        );
    }
    // 行が無い回（質問だけ返った回など）も、問答の控えは作る（あとで gekidan cancel で指せるように）
    record(home, project, session, &lines);
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn rounds_accumulate_per_session_and_odd_ids_are_skipped() {
        let home = std::env::temp_dir().join(format!(
            "gekidan-ledger-test-{}-{}",
            std::process::id(),
            std::time::SystemTime::now()
                .duration_since(std::time::UNIX_EPOCH)
                .unwrap()
                .as_nanos()
        ));
        record_round(
            &home,
            "app",
            &json!({"session": "s-1", "changes": ["+ a [P3]: x"]}),
        );
        record_round(
            &home,
            "app",
            &json!({"session": "s-1", "changes": ["~ b: y", "+ a [P3]: x"]}),
        );
        assert_eq!(load(&home, "app", "s-1"), vec!["+ a [P3]: x", "~ b: y"]);
        assert!(load(&home, "app", "s-2").is_empty());
        record(&home, "app", "../evil", &["+ z: z".to_string()]);
        assert!(load(&home, "app", "../evil").is_empty());
        assert!(!home.join("evil.json").exists());
        let _ = fs::remove_dir_all(&home);
    }
}
