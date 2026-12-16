use crate::net;
use serde_json::{json, Value};
use std::io::Write;
use std::path::{Path, PathBuf};

const ALLOWED_HOSTS: [&str; 3] = [
    "https://github.com/",
    "https://objects.githubusercontent.com/",
    "https://release-assets.githubusercontent.com/",
];

/// Скачивать обновление разрешено только с доверенных доменов GitHub.
pub fn allowed_update_url(url: &str) -> bool {
    ALLOWED_HOSTS.iter().any(|p| url.starts_with(p)) && !url.contains("..")
}

/// Выбирает ссылку на Windows-архив из JSON релиза GitHub.
/// Ищет `*win64.zip`, затем любой `*win64*.zip`, затем первый `.zip` с исходником не берём.
pub fn pick_asset_url(release: &Value) -> String {
    let empty: Vec<Value> = Vec::new();
    let assets = release["assets"].as_array().unwrap_or(&empty);
    let find = |pred: &dyn Fn(&str) -> bool| -> Option<String> {
        assets
            .iter()
            .filter_map(|a| a["name"].as_str().map(|n| (n, a)))
            .find(|(n, _)| pred(&n.to_lowercase()))
            .and_then(|(_, a)| a["browser_download_url"].as_str())
            .map(|s| s.to_string())
    };
    if let Some(u) = find(&|n| n.ends_with("win64.zip")) {
        return u;
    }
    if let Some(u) = find(&|n| n.contains("win64") && n.ends_with(".zip")) {
        return u;
    }
    // Резерв: ссылка по тегу, даже если GitHub API не вернул assets.
    let tag = release["tag_name"].as_str().unwrap_or("").trim();
    if let Some(ver) = tag.strip_prefix('v') {
        if !ver.is_empty() {
            let name = format!("LarpXNext-{}-win64.zip", ver);
            return format!(
                "https://github.com/sunsetcomp/LarpX/releases/download/{}/{}",
                tag, name
            );
        }
    }
    String::new()
}

fn safe_extract(zpath: &Path, stage: &Path) -> Result<(), String> {
    let f = std::fs::File::open(zpath).map_err(|e| e.to_string())?;
    let mut za = zip::ZipArchive::new(f).map_err(|e| e.to_string())?;
    if za.len() > 4000 {
        return Err("too many files".into());
    }
    let mut total = 0u64;
    for i in 0..za.len() {
        let mut ent = za.by_index(i).map_err(|e| e.to_string())?;
        let norm = ent.name().replace('\\', "/");
        let mut rel = PathBuf::new();
        let mut bad = false;
        for part in norm.split('/') {
            if part.is_empty() || part == "." {
                continue;
            }
            if part == ".." || part.contains(':') || part.chars().any(|c| (c as u32) < 0x20) {
                bad = true;
                break;
            }
            rel.push(part);
        }
        if bad || rel.as_os_str().is_empty() {
            continue;
        }
        let out = stage.join(&rel);
        if ent.is_dir() {
            let _ = std::fs::create_dir_all(&out);
            continue;
        }
        if let Some(p) = out.parent() {
            let _ = std::fs::create_dir_all(p);
        }
        let mut dst = std::fs::File::create(&out).map_err(|e| e.to_string())?;
        let copied = std::io::copy(&mut ent, &mut dst).map_err(|e| e.to_string())?;
        total += copied;
        if total > 400 * 1024 * 1024 {
            return Err("archive too large".into());
        }
    }
    Ok(())
}

#[tauri::command]
pub async fn install_update(app: tauri::AppHandle, url: String) -> Result<Value, String> {
    if !allowed_update_url(&url) {
        return Ok(json!({"ok": false, "error": "bad url"}));
    }
    let res = tauri::async_runtime::spawn_blocking(move || -> Result<Value, String> {
        let c = net::client(600, Some("LarpXNext"));
        let bytes = c
            .get(&url)
            .send()
            .map_err(|e| format!("download failed: {}", e))?
            .bytes()
            .map_err(|e| format!("download read failed: {}", e))?;
        if bytes.len() < 10_000_000 {
            return Err(format!("download too small ({} bytes)", bytes.len()));
        }
        let tmp = std::env::temp_dir().join("LarpXNext-update");
        let _ = std::fs::remove_dir_all(&tmp);
        let _ = std::fs::create_dir_all(&tmp);
        let zpath = tmp.join("update.zip");
        std::fs::write(&zpath, &bytes).map_err(|e| format!("write zip: {}", e))?;
        let stage = tmp.join("stage");
        let _ = std::fs::create_dir_all(&stage);
        safe_extract(&zpath, &stage).map_err(|e| format!("extract failed: {}", e))?;
        if !stage.join("LarpXNext.exe").exists() {
            return Err("extract failed: LarpXNext.exe not found in archive".into());
        }
        let exe = std::env::current_exe().map_err(|e| e.to_string())?;
        let dir = exe.parent().ok_or("no exe dir")?.to_path_buf();
        let cmd = tmp.join("update.cmd");
        let script = format!(
            "@echo off\r\n:wait\r\ntasklist /fi \"imagename eq LarpXNext.exe\" | find /i \"LarpXNext.exe\" >nul\r\nif not errorlevel 1 ( timeout /t 1 /nobreak >nul & goto wait )\r\nrobocopy \"{}\" \"{}\" /E /IS /IT /R:3 /W:1 /NFL /NDL /NJH /NJS /NP >nul\r\nif exist \"{}\" start \"\" \"{}\"\r\n",
            stage.display(),
            dir.display(),
            exe.display(),
            exe.display()
        );
        std::fs::write(&cmd, script).map_err(|e| e.to_string())?;
        use std::os::windows::process::CommandExt;
        std::process::Command::new("cmd.exe")
            .arg("/C")
            .arg(&cmd)
            .creation_flags(0x08000000)
            .spawn()
            .map_err(|e| e.to_string())?;
        let mut _log = std::fs::File::create(tmp.join("update.log")).ok();
        if let Some(f) = _log.as_mut() {
            let _ = writeln!(f, "update: {} -> {} ({} bytes)", url, dir.display(), bytes.len());
        }
        Ok(json!({"ok": true}))
    })
    .await
    .map_err(|e| e.to_string())??;
    if res["ok"].as_bool().unwrap_or(false) {
        let a = app.clone();
        std::thread::spawn(move || {
            std::thread::sleep(std::time::Duration::from_millis(900));
            a.exit(0);
        });
    }
    Ok(res)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn only_github_update_urls_are_allowed() {
        assert!(allowed_update_url("https://github.com/sunsetcomp/LarpX/releases/download/v3.6.0/LarpXNext-3.6.0-win64.zip"));
        assert!(allowed_update_url("https://objects.githubusercontent.com/abc"));
        assert!(!allowed_update_url("https://evil.example/file.zip"));
        assert!(!allowed_update_url("http://github.com/file.zip"));
        assert!(!allowed_update_url("https://github.com/../../evil"));
    }

    #[test]
    fn picks_win64_asset_or_falls_back_to_tag() {
        let rel = json!({
            "tag_name": "v3.7.0",
            "assets": [
                {"name": "LarpXNext-3.7.0-win64.zip", "browser_download_url": "https://github.com/sunsetcomp/LarpX/releases/download/v3.7.0/LarpXNext-3.7.0-win64.zip"},
                {"name": "LarpXNext-Source-3.7.0.zip", "browser_download_url": "https://github.com/x/source.zip"}
            ]
        });
        assert_eq!(pick_asset_url(&rel), "https://github.com/sunsetcomp/LarpX/releases/download/v3.7.0/LarpXNext-3.7.0-win64.zip");

        let no_assets = json!({"tag_name": "v3.7.0", "assets": []});
        assert_eq!(pick_asset_url(&no_assets), "https://github.com/sunsetcomp/LarpX/releases/download/v3.7.0/LarpXNext-3.7.0-win64.zip");

        let empty = json!({"tag_name": "", "assets": []});
        assert_eq!(pick_asset_url(&empty), "");
    }
}
