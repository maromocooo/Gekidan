//! 登録したプロジェクトの置き場（`projects.json`）。
//!
//! 置き場のフォルダは `GEKIDAN_HOME`。無ければ `XDG_CONFIG_HOME/gekidan`、それも無ければ `~/.config/gekidan`。
//! `GEKIDAN_HOME` があるときは、そのほかの場所に何も書かない。

use serde_json::{json, Value};
use std::env;
use std::fs;
use std::path::{Component, Path, PathBuf};

const FILE: &str = "projects.json";

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Project {
    pub name: String,
    pub path: PathBuf,
}

/// 置き場のフォルダ。
pub fn home_dir() -> Result<PathBuf, String> {
    if let Some(h) = env::var_os("GEKIDAN_HOME").filter(|v| !v.is_empty()) {
        return Ok(absolute(Path::new(&h)));
    }
    if let Some(x) = env::var_os("XDG_CONFIG_HOME").filter(|v| !v.is_empty()) {
        return Ok(absolute(Path::new(&x)).join("gekidan"));
    }
    match env::var_os("HOME").filter(|v| !v.is_empty()) {
        Some(h) => Ok(PathBuf::from(h).join(".config").join("gekidan")),
        None => Err(
            "登録の置き場が決められません（GEKIDAN_HOME・XDG_CONFIG_HOME・HOME のどれも無い）"
                .into(),
        ),
    }
}

/// 絶対パスにする（シンボリックリンクはたどらず、`.` と `..` を畳む）。
pub fn absolute(p: &Path) -> PathBuf {
    let joined = if p.is_absolute() {
        p.to_path_buf()
    } else {
        env::current_dir()
            .map(|c| c.join(p))
            .unwrap_or_else(|_| p.to_path_buf())
    };
    let mut out = PathBuf::new();
    for c in joined.components() {
        match c {
            Component::CurDir => {}
            Component::ParentDir => {
                out.pop();
            }
            other => out.push(other.as_os_str()),
        }
    }
    out
}

/// 入口の入れ方を残すキー（`projects.json` の各プロジェクトの項目）。
pub const ENQUEUE_KEY: &str = "enqueue";
/// プロジェクトごとに選べる入口の入れ方（`default` は設定を消す）。
pub const ENQUEUE_VALUES: [&str; 3] = ["now", "review", "default"];

/// 置き場の `projects.json` をそのまま読む（無ければ `{"projects": []}`）。
fn read_doc(home: &Path) -> Result<Value, String> {
    let file = home.join(FILE);
    let text = match fs::read_to_string(&file) {
        Ok(t) => t,
        Err(e) if e.kind() == std::io::ErrorKind::NotFound => return Ok(json!({ "projects": [] })),
        Err(e) => return Err(format!("{} が読めません: {e}", file.display())),
    };
    let mut v: Value = serde_json::from_str(&text)
        .map_err(|e| format!("{} が JSON として読めません: {e}", file.display()))?;
    if !v.is_object() {
        return Err(format!(
            "{} が JSON のオブジェクトではありません",
            file.display()
        ));
    }
    if !v.get("projects").is_some_and(Value::is_array) {
        v["projects"] = json!([]);
    }
    Ok(v)
}

fn entries(doc: &Value) -> impl Iterator<Item = &Value> {
    doc.get("projects")
        .and_then(Value::as_array)
        .into_iter()
        .flatten()
}

fn entry_project(p: &Value) -> Option<Project> {
    let (Some(name), Some(path)) = (
        p.get("name").and_then(Value::as_str),
        p.get("path").and_then(Value::as_str),
    ) else {
        return None;
    };
    Some(Project {
        name: name.to_string(),
        path: PathBuf::from(path),
    })
}

/// 登録を読む（置き場もファイルも無ければ空）。
pub fn load() -> Result<Vec<Project>, String> {
    load_in(&home_dir()?)
}

/// 置き場 `home` の登録を読む。
pub fn load_in(home: &Path) -> Result<Vec<Project>, String> {
    Ok(entries(&read_doc(home)?)
        .filter_map(entry_project)
        .collect())
}

/// 登録の一覧を、各項目に `enqueue`（設定が無ければ `null`）を付けて返す（`project list --json` の形）。
pub fn list_json() -> Result<Vec<Value>, String> {
    let doc = read_doc(&home_dir()?)?;
    Ok(entries(&doc)
        .filter_map(|e| {
            let p = entry_project(e)?;
            let mut v = to_json(&p);
            v[ENQUEUE_KEY] = e
                .get(ENQUEUE_KEY)
                .filter(|x| x.is_string())
                .cloned()
                .unwrap_or(Value::Null);
            Some(v)
        })
        .collect())
}

/// 置き場 `home` の、プロジェクト `name` の `enqueue` の設定（無い・登録が無いときは `None`）。
pub fn enqueue_of(home: &Path, name: &str) -> Result<Option<String>, String> {
    let doc = read_doc(home)?;
    let Some(e) = entries(&doc).find(|e| e.get("name").and_then(Value::as_str) == Some(name))
    else {
        return Ok(None);
    };
    match e.get(ENQUEUE_KEY) {
        None | Some(Value::Null) => Ok(None),
        Some(Value::String(s)) => Ok(Some(s.clone())),
        Some(other) => Err(format!(
            "{} のプロジェクト「{name}」の \"{ENQUEUE_KEY}\" は \"now\" か \"review\" にしてください（いまは {other}）",
            home.join(FILE).display()
        )),
    }
}

fn write_doc(doc: &Value) -> Result<(), String> {
    let dir = home_dir()?;
    fs::create_dir_all(&dir).map_err(|e| format!("{} が作れません: {e}", dir.display()))?;
    let text = serde_json::to_string_pretty(doc).expect("JSON にできる") + "\n";
    let file = dir.join(FILE);
    let tmp = dir.join(format!(".{FILE}.{}.tmp", std::process::id()));
    fs::write(&tmp, text).map_err(|e| format!("{} に書けません: {e}", tmp.display()))?;
    fs::rename(&tmp, &file).map_err(|e| {
        let _ = fs::remove_file(&tmp);
        format!("{} に書けません: {e}", file.display())
    })
}

pub fn to_json(p: &Project) -> Value {
    json!({ "name": p.name, "path": p.path.to_string_lossy() })
}

fn check_name(name: &str) -> Result<(), String> {
    if name.is_empty() {
        return Err("名前が空です".into());
    }
    if name
        .chars()
        .any(|c| c.is_whitespace() || c.is_control() || c == '/' || c == '\\')
    {
        return Err(format!(
            "名前「{name}」に、空白・制御文字・/・\\ は使えません"
        ));
    }
    Ok(())
}

/// 登録する。同じ名前の 2 回目と、無いパスは断る（ほかのプロジェクトの項目と設定はそのまま残す）。
pub fn add(path: &Path, name: &str) -> Result<Project, String> {
    check_name(name)?;
    let abs = absolute(path);
    if !abs.is_dir() {
        return Err(format!(
            "{} はフォルダとして存在しません（登録しませんでした）",
            abs.display()
        ));
    }
    let mut doc = read_doc(&home_dir()?)?;
    if let Some(p) = entries(&doc)
        .filter_map(entry_project)
        .find(|p| p.name == name)
    {
        return Err(format!("名前「{name}」はもう登録されています（場所: {}）。別の名前にするか、先に gekidan project remove {name} を打ってください", p.path.display()));
    }
    let p = Project {
        name: name.to_string(),
        path: abs,
    };
    doc["projects"]
        .as_array_mut()
        .expect("read_doc が配列にする")
        .push(to_json(&p));
    write_doc(&doc)?;
    Ok(p)
}

/// 外す。無い名前は断る（ほかのプロジェクトの項目と設定はそのまま残す）。
pub fn remove(name: &str) -> Result<Project, String> {
    let mut doc = read_doc(&home_dir()?)?;
    let arr = doc["projects"]
        .as_array_mut()
        .expect("read_doc が配列にする");
    let Some(i) = arr
        .iter()
        .position(|e| entry_project(e).is_some_and(|p| p.name == name))
    else {
        return Err(format!(
            "名前「{name}」は登録されていません（gekidan project list で一覧が見られます）"
        ));
    };
    let p = entry_project(&arr.remove(i)).expect("見つけた項目");
    write_doc(&doc)?;
    Ok(p)
}

/// プロジェクト `name` の入口の入れ方を選ぶ（`now`・`review` は残し、`default` は消す）。
/// 登録していない名前と、ほかの値は、何も変えずに断る。
pub fn set_enqueue(name: &str, value: &str) -> Result<Project, String> {
    if !ENQUEUE_VALUES.contains(&value) {
        return Err(format!(
            "--enqueue の値「{value}」は使えません。now（すぐ入れる）・review（入れずに、入れるコマンドを返す）・default（プロジェクトの設定を消して全体の設定に従う）のどれかにしてください（何も変えていません）"
        ));
    }
    let mut doc = read_doc(&home_dir()?)?;
    let arr = doc["projects"]
        .as_array_mut()
        .expect("read_doc が配列にする");
    let Some(e) = arr
        .iter_mut()
        .find(|e| entry_project(e).is_some_and(|p| p.name == name))
    else {
        return Err(format!(
            "名前「{name}」は登録されていません（gekidan project list で一覧が見られます。何も変えていません）"
        ));
    };
    let o = e
        .as_object_mut()
        .expect("entry_project が読めた項目はオブジェクト");
    if value == "default" {
        o.remove(ENQUEUE_KEY);
    } else {
        o.insert(ENQUEUE_KEY.into(), json!(value));
    }
    let p = entry_project(e).expect("見つけた項目");
    write_doc(&doc)?;
    Ok(p)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn absolute_folds_dots() {
        assert_eq!(absolute(Path::new("/a/./b/../c")), PathBuf::from("/a/c"));
    }

    #[test]
    fn names_with_spaces_are_refused() {
        assert!(check_name("app a").is_err());
        assert!(check_name("").is_err());
        assert!(check_name("app-a").is_ok());
    }
}
