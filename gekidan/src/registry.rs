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

/// 登録を読む（置き場もファイルも無ければ空）。
pub fn load() -> Result<Vec<Project>, String> {
    let file = home_dir()?.join(FILE);
    let text = match fs::read_to_string(&file) {
        Ok(t) => t,
        Err(e) if e.kind() == std::io::ErrorKind::NotFound => return Ok(Vec::new()),
        Err(e) => return Err(format!("{} が読めません: {e}", file.display())),
    };
    let v: Value = serde_json::from_str(&text)
        .map_err(|e| format!("{} が JSON として読めません: {e}", file.display()))?;
    let mut out = Vec::new();
    for p in v
        .get("projects")
        .and_then(Value::as_array)
        .into_iter()
        .flatten()
    {
        let (Some(name), Some(path)) = (
            p.get("name").and_then(Value::as_str),
            p.get("path").and_then(Value::as_str),
        ) else {
            continue;
        };
        out.push(Project {
            name: name.to_string(),
            path: PathBuf::from(path),
        });
    }
    Ok(out)
}

fn save(projects: &[Project]) -> Result<(), String> {
    let dir = home_dir()?;
    fs::create_dir_all(&dir).map_err(|e| format!("{} が作れません: {e}", dir.display()))?;
    let v = json!({ "projects": projects.iter().map(to_json).collect::<Vec<_>>() });
    let text = serde_json::to_string_pretty(&v).expect("JSON にできる") + "\n";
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

/// 登録する。同じ名前の 2 回目と、無いパスは断る。
pub fn add(path: &Path, name: &str) -> Result<Project, String> {
    check_name(name)?;
    let abs = absolute(path);
    if !abs.is_dir() {
        return Err(format!(
            "{} はフォルダとして存在しません（登録しませんでした）",
            abs.display()
        ));
    }
    let mut projects = load()?;
    if let Some(p) = projects.iter().find(|p| p.name == name) {
        return Err(format!("名前「{name}」はもう登録されています（場所: {}）。別の名前にするか、先に gekidan project remove {name} を打ってください", p.path.display()));
    }
    let p = Project {
        name: name.to_string(),
        path: abs,
    };
    projects.push(p.clone());
    save(&projects)?;
    Ok(p)
}

/// 外す。無い名前は断る。
pub fn remove(name: &str) -> Result<Project, String> {
    let mut projects = load()?;
    let Some(i) = projects.iter().position(|p| p.name == name) else {
        return Err(format!(
            "名前「{name}」は登録されていません（gekidan project list で一覧が見られます）"
        ));
    };
    let p = projects.remove(i);
    save(&projects)?;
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
