use crate::net;
use serde_json::{json, Value};

const ALLOWED_HOSTS: [&str; 3] = [
    "https://github.com/",
    "https://objects.githubusercontent.com/",
    "https://release-assets.githubusercontent.com/",
];

/// Скачивать обновление разрешено только с доверенных доменов GitHub.
pub fn allowed_update_url(url: &str) -> bool {
    ALLOWED_HOSTS.iter().any(|p| url.starts_with(p)) && !url.contains("..")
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
            .map_err(|e| e.to_string())?
            .bytes()
            .map_err(|e| e.to_string())?;
        if bytes.len() < 10_000_000 {
            return Err("download too small".into());
        }
        let tmp = std::env::temp_dir().join("LarpXNext-update");
        let _ = std::fs::remove_dir_all(&tmp);
        let _ = std::fs::create_dir_all(&tmp);
        let zpath = tmp.join("update.zip");
        std::fs::write(&zpath, &bytes).map_err(|e| e.to_string())?;
        let stage = tmp.join("stage");
        let _ = std::fs::create_dir_all(&stage);
        let st = std::process::Command::new("tar.exe")
            .args(["-xf", &zpath.to_string_lossy(), "-C", &stage.to_string_lossy()])
            .status()
            .map_err(|e| e.to_string())?;
        if !st.success() || !stage.join("LarpXNext.exe").exists() {
            return Err("extract failed".into());
        }
        let exe = std::env::current_exe().map_err(|e| e.to_string())?;
        let dir = exe.parent().ok_or("no exe dir")?.to_path_buf();
        let cmd = tmp.join("update.cmd");
        let script = format!(
            "@echo off\r\n:wait\r\ntasklist /fi \"imagename eq LarpXNext.exe\" | find /i \"LarpXNext.exe\" >nul\r\nif not errorlevel 1 ( timeout /t 1 /nobreak >nul & goto wait )\r\nxcopy /e /y /i \"{}\" \"{}\\\"\r\nstart \"\" \"{}\"\r\n",
            stage.display(),
            dir.display(),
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
        Ok(json!({"ok": true}))
    })
    .await
    .map_err(|e| e.to_string())??;
    if res["ok"].as_bool().unwrap_or(false) {
        let a = app.clone();
        std::thread::spawn(move || {
            std::thread::sleep(std::time::Duration::from_millis(800));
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
        assert!(allowed_update_url("https://github.com/sunsetcomp/LarpX/releases/download/v3.3.0/LarpXNext-3.3.0-win64.zip"));
        assert!(allowed_update_url("https://objects.githubusercontent.com/abc"));
        assert!(!allowed_update_url("https://evil.example/file.zip"));
        assert!(!allowed_update_url("http://github.com/file.zip"));
        assert!(!allowed_update_url("https://github.com/../../evil"));
    }
}
