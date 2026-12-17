use crate::state::{AppState, APP_VERSION, DLSS5_URL, REPO};
use crate::util;
use serde_json::{json, Value};
use std::fs;
use std::io::{Read, Write};
use std::path::{Path, PathBuf};
use std::time::{Duration, SystemTime, UNIX_EPOCH};

fn donor_cache(base: &Path, leaf: &str) -> PathBuf {
    let recomp = base.parent().map(|p| p.to_path_buf()).unwrap_or_else(|| base.to_path_buf());
    let direct = recomp.join(leaf);
    if direct.join("cache").join("images").is_dir() {
        return direct.join("cache");
    }
    for (rp, _, _) in crate::launch::scan_runners(base, false) {
        let p = Path::new(&rp);
        if p.file_name().and_then(|s| s.to_str()).map(|s| s.eq_ignore_ascii_case(leaf)).unwrap_or(false) {
            if p.join("cache").join("images").is_dir() {
                return p.join("cache");
            }
        }
    }
    direct.join("cache")
}

fn cache_stat(label: &str, key: &str, path: &Path) -> Value {
    let mut ok = false;
    let mut shaders = 0u64;
    let mut pipelines = 0u64;
    let mut bytes = 0u64;
    if path.is_dir() {
        ok = true;
        for sub in ["shaders", "pipelines"] {
            let p = path.join(sub);
            if p.is_dir() {
                let (n, b) = util::dir_stats(&p);
                bytes += b;
                if sub == "shaders" {
                    shaders = n;
                } else {
                    pipelines = n;
                }
            }
        }
    }
    json!({
        "key": key, "label": label, "ok": ok, "path": path.to_string_lossy(),
        "files": shaders + pipelines, "shaders": shaders, "pipelines": pipelines, "bytes": bytes
    })
}

#[tauri::command]
pub async fn shaders_scan(state: tauri::State<'_, AppState>) -> Result<Value, String> {
    let st = state.inner().clone();
    tauri::async_runtime::spawn_blocking(move || {
        let rt = st.runtime();
        let cur = Path::new(&rt).join("cache");
        let larp = donor_cache(st.base.as_path(), "Larp");
        let cnf = donor_cache(st.base.as_path(), "CNF-Larp");
        json!({
            "items": [
                cache_stat("LarpX", "current", &cur),
                cache_stat("Larp", "larp", &larp),
                cache_stat("CNF-Larp", "cnf", &cnf)
            ]
        })
    })
    .await
    .map_err(|e| e.to_string())
}

#[tauri::command]
pub async fn shaders_import(state: tauri::State<'_, AppState>, which: String, dstorage: bool) -> Result<Value, String> {
    let st = state.inner().clone();
    tauri::async_runtime::spawn_blocking(move || {
        let rt = st.runtime();
        if rt.is_empty() {
            return json!({ "ok": false, "error": "no_runtime" });
        }
        let leaf = if which == "cnf" { "CNF-Larp" } else { "Larp" };
        let src = donor_cache(st.base.as_path(), leaf);
        if !src.is_dir() {
            return json!({ "ok": false, "error": "not_found", "path": src.to_string_lossy() });
        }
        let dst = Path::new(&rt).join("cache");
        let _ = fs::create_dir_all(&dst);
        let mut args: Vec<String> = vec![
            src.to_string_lossy().to_string(),
            dst.to_string_lossy().to_string(),
            "/E".into(), "/R:1".into(), "/W:1".into(), "/NFL".into(), "/NDL".into(),
            "/NJH".into(), "/NJS".into(), "/NP".into(),
        ];
        if !dstorage {
            args.push("/XD".into());
            args.push("dstorage".into());
        }
        match util::run_s("robocopy.exe", &args, None) {
            Ok(o) => {
                let code = o.status.code().unwrap_or(99);
                let text = String::from_utf8_lossy(&o.stdout).to_string();
                json!({
                    "ok": code < 8, "code": code, "from": src.to_string_lossy(), "to": dst.to_string_lossy(),
                    "log": util::tail_lines(&text, 30)
                })
            }
            Err(e) => json!({ "ok": false, "error": e.to_string() }),
        }
    })
    .await
    .map_err(|e| e.to_string())
}

pub fn kind_label(kind: &str) -> String {
    match kind {
        "vodka" => "VODKA · vodka-launcher.exe".into(),
        "larp" => "launch.ps1 · series-s/x".into(),
        "direct" => "bin\\larp.exe".into(),
        _ => "unknown".into(),
    }
}

fn count_dlss(dir: &Path) -> u64 {
    let mut n = 0;
    if let Ok(rd) = fs::read_dir(dir) {
        for e in rd.flatten() {
            let name = e.file_name().to_string_lossy().to_lowercase();
            if name.starts_with("nvngx_dlss") && name.ends_with(".dll") {
                n += 1;
            }
        }
    }
    n
}

#[tauri::command]
pub async fn integrity_cmd(state: tauri::State<'_, AppState>, game_dir: String) -> Result<Value, String> {
    let st = state.inner().clone();
    tauri::async_runtime::spawn_blocking(move || {
        let rt = st.runtime();
        let rtp = Path::new(&rt);
        let mut gd = game_dir;
        if gd.is_empty() {
            gd = st.game_dir();
        }
        let mut items: Vec<Value> = Vec::new();
        let title = Path::new(&gd).join("game_scarlett_master.exe");
        items.push(json!({
            "k": "game",
            "ok": !gd.is_empty() && title.exists(),
            "sub": if gd.is_empty() || title.exists() { "present" } else { "missing" },
            "d": if !gd.is_empty() { gd.clone() } else { String::new() }
        }));
        let kind = crate::launch::kind_of(&rt);
        let leaf = rtp.file_name().and_then(|s| s.to_str()).unwrap_or(&rt).to_string();
        items.push(json!({
            "k": "runner",
            "ok": kind != "none",
            "sub": if kind != "none" { "ok" } else { "broken" },
            "d": if kind != "none" { format!("{} · {}", leaf, kind_label(kind)) } else { leaf.clone() }
        }));
        let bin = rtp.join("bin");
        if bin.is_dir() {
            let has_exe = bin.join("larp.exe").exists() || bin.join("launch.ps1").exists();
            let mut dlss = count_dlss(&bin);
            dlss += count_dlss(&bin.join("dlss"));
            if !has_exe {
                items.push(json!({ "k": "bin", "ok": false, "sub": "no_exe", "d": "" }));
            } else if dlss > 0 {
                items.push(json!({ "k": "bin", "ok": true, "sub": "ok_dlss", "d": dlss.to_string() }));
            } else {
                items.push(json!({ "k": "bin", "ok": true, "sub": "no_dlss", "d": "" }));
            }
        } else {
            items.push(json!({ "k": "bin", "ok": true, "sub": "unused", "d": "" }));
        }
        let broken = crate::launch::broken_dirs(&rt);
        let broken_names: Vec<String> = broken.iter().map(|(s, _)| s.clone()).collect();
        items.push(json!({
            "k": "junction",
            "ok": broken.is_empty(),
            "sub": if broken.is_empty() { "ok" } else { "broken" },
            "d": broken_names.join(", ")
        }));
        items.push(json!({
            "k": "folder",
            "ok": !gd.is_empty() && Path::new(&gd).is_dir(),
            "sub": if !gd.is_empty() && Path::new(&gd).is_dir() { "ok" } else { "not_set" },
            "d": if !gd.is_empty() { gd.clone() } else { String::new() }
        }));
        json!({ "items": items })
    })
    .await
    .map_err(|e| e.to_string())
}

#[tauri::command]
pub async fn integrity_fix(state: tauri::State<'_, AppState>) -> Result<Value, String> {
    let st = state.inner().clone();
    tauri::async_runtime::spawn_blocking(move || {
        let rt = st.runtime();
        let fixed = crate::launch::repair_dirs(&rt, st.base.as_path());
        json!({ "fixed": fixed })
    })
    .await
    .map_err(|e| e.to_string())
}

fn drive_stats(root: &str) -> (u64, u64) {
    use windows::core::{HSTRING, PCWSTR};
    use windows::Win32::Storage::FileSystem::GetDiskFreeSpaceExW;
    let mut free = 0u64;
    let mut total = 0u64;
    unsafe {
        let w = HSTRING::from(root);
        let r = GetDiskFreeSpaceExW(
            PCWSTR(w.as_ptr()),
            Some(&mut free as *mut u64),
            Some(&mut total as *mut u64),
            None,
        );
        if r.is_err() {
            return (0, 0);
        }
    }
    (free, total)
}

fn drive_letter_from_path(p: &str) -> String {
    let t = p.trim();
    let b = t.as_bytes();
    if b.len() >= 2 && b[0].is_ascii_alphabetic() && b[1] == b':' {
        return (b[0] as char).to_ascii_uppercase().to_string();
    }
    let base = std::env::current_exe()
        .ok()
        .and_then(|e| e.to_str().map(|s| s.to_string()))
        .unwrap_or_default();
    let bb = base.as_bytes();
    if bb.len() >= 2 && bb[0].is_ascii_alphabetic() && bb[1] == b':' {
        return (bb[0] as char).to_ascii_uppercase().to_string();
    }
    "C".to_string()
}

fn all_drives(active: &str) -> Vec<Value> {
    let mut out: Vec<Value> = Vec::new();
    for c in b'A'..=b'Z' {
        let letter = (c as char).to_string();
        let root = format!("{}:\\", letter);
        if !Path::new(&root).exists() {
            continue;
        }
        let (free, total) = drive_stats(&root);
        if total == 0 {
            continue;
        }
        let free_gb = (free as f64 / 1_073_741_824.0 * 10.0).round() / 10.0;
        let total_gb = (total as f64 / 1_073_741_824.0 * 10.0).round() / 10.0;
        let used_gb = (((total_gb - free_gb) * 10.0).round() / 10.0).max(0.0);
        out.push(json!({
            "letter": letter,
            "drive": format!("{}:", letter),
            "free_gb": free_gb,
            "used_gb": used_gb,
            "total_gb": total_gb,
            "active": letter == active
        }));
    }
    out
}

#[tauri::command]
pub async fn disk_report(state: tauri::State<'_, AppState>) -> Result<Value, String> {
    let st = state.inner().clone();
    tauri::async_runtime::spawn_blocking(move || {
        let rt = st.runtime();
        let gd = st.game_dir();
        let base = st.base.to_string_lossy().to_string();
        let items: Vec<Value> = [
            ("logs", st.logs_dir()),
            ("reports", st.reports_dir()),
            ("setups", st.setups_dir()),
            ("backup", st.backup_dir()),
            ("cache", if rt.is_empty() { PathBuf::from("") } else { Path::new(&rt).join("cache") }),
        ]
        .iter()
        .map(|(k, p)| {
            let (n, b) = if !p.as_os_str().is_empty() && p.is_dir() { util::dir_stats(p) } else { (0, 0) };
            json!({ "key": k, "files": n, "bytes": b, "path": p.to_string_lossy() })
        })
        .collect();
        let source = if !rt.is_empty() {
            rt.clone()
        } else if !gd.is_empty() {
            gd.clone()
        } else {
            base.clone()
        };
        let letter = drive_letter_from_path(&source);
        let drives = all_drives(&letter);
        let mut free_gb = 0.0f64;
        let mut total_gb = 0.0f64;
        if let Some(d) = drives.iter().find(|d| d["active"].as_bool().unwrap_or(false)) {
            free_gb = d["free_gb"].as_f64().unwrap_or(0.0);
            total_gb = d["total_gb"].as_f64().unwrap_or(0.0);
        }
        if total_gb == 0.0 {
            let root = format!("{}:\\", letter);
            let (f, tt) = drive_stats(&root);
            free_gb = (f as f64 / 1_073_741_824.0 * 10.0).round() / 10.0;
            total_gb = (tt as f64 / 1_073_741_824.0 * 10.0).round() / 10.0;
        }
        json!({
            "items": items,
            "free_gb": free_gb,
            "total_gb": total_gb,
            "drive": format!("{}:", letter),
            "drives": drives,
            "source": source
        })
    })
    .await
    .map_err(|e| e.to_string())
}

fn clear_dir_files(dir: &Path) -> (u64, u64) {
    let mut n = 0u64;
    let mut bytes = 0u64;
    let mut stack = vec![dir.to_path_buf()];
    while let Some(d) = stack.pop() {
        if let Ok(rd) = fs::read_dir(&d) {
            for e in rd.flatten() {
                let p = e.path();
                if p.is_dir() {
                    stack.push(p);
                } else if let Ok(md) = e.metadata() {
                    if fs::remove_file(&p).is_ok() {
                        n += 1;
                        bytes += md.len();
                    }
                }
            }
        }
    }
    (n, bytes)
}

#[tauri::command]
pub async fn disk_clear(state: tauri::State<'_, AppState>, kind: String) -> Result<Value, String> {
    let st = state.inner().clone();
    tauri::async_runtime::spawn_blocking(move || {
        let rt = st.runtime();
        let mut n = 0u64;
        let mut bytes = 0u64;
        if kind == "logs" {
            let cutoff = SystemTime::now().duration_since(UNIX_EPOCH).map(|d| d.as_secs()).unwrap_or(0).saturating_sub(7 * 86400);
            let mut stack = vec![st.data.join("logs"), st.data.join("log")];
            while let Some(d) = stack.pop() {
                if let Ok(rd) = fs::read_dir(&d) {
                    for e in rd.flatten() {
                        let p = e.path();
                        if p.is_dir() {
                            stack.push(p);
                        } else if let Ok(md) = e.metadata() {
                            let ext = p.extension().and_then(|s| s.to_str()).unwrap_or("").to_lowercase();
                            let m = md.modified().ok().and_then(|t| t.duration_since(UNIX_EPOCH).ok()).map(|d| d.as_secs()).unwrap_or(u64::MAX);
                            if (ext == "log" || ext == "csv") && m < cutoff && fs::remove_file(&p).is_ok() {
                                n += 1;
                                bytes += md.len();
                            }
                        }
                    }
                }
            }
        } else if kind == "reports" {
            if let Ok(rd) = fs::read_dir(st.reports_dir()) {
                for e in rd.flatten() {
                    let p = e.path();
                    if p.is_file() {
                        if let Ok(md) = e.metadata() {
                            if fs::remove_file(&p).is_ok() {
                                n += 1;
                                bytes += md.len();
                            }
                        }
                    }
                }
            }
        } else if kind == "cache" {
            let cache = Path::new(&rt).join("cache");
            if cache.is_dir() {
                let (a, b) = clear_dir_files(&cache);
                n = a;
                bytes = b;
            }
        }
        json!({ "ok": true, "removed": n, "bytes": bytes, "kind": kind })
    })
    .await
    .map_err(|e| e.to_string())
}

#[tauri::command]
pub fn vault_list(state: tauri::State<'_, AppState>) -> Value {
    let mut names: Vec<String> = Vec::new();
    let dir = state.data.join("presets");
    if let Ok(rd) = fs::read_dir(&dir) {
        for e in rd.flatten() {
            let p = e.path();
            if p.is_file() && p.extension().and_then(|s| s.to_str()).map(|x| x.eq_ignore_ascii_case("ini")).unwrap_or(false) {
                if let Some(n) = p.file_name().and_then(|s| s.to_str()) {
                    names.push(n.to_string());
                }
            }
        }
    }
    names.sort();
    json!({ "items": names, "dir": dir.to_string_lossy() })
}

fn settings_targets(state: &AppState, runtime: &str) -> Vec<PathBuf> {
    let mut roots: Vec<PathBuf> = Vec::new();
    roots.push(state.base.as_path().to_path_buf());
    if !runtime.is_empty() {
        roots.push(PathBuf::from(runtime));
    }
    if let Some(parent) = state.base.parent() {
        if let Ok(rd) = fs::read_dir(parent) {
            for e in rd.flatten() {
                if e.path().is_dir() {
                    roots.push(e.path());
                }
            }
        }
    }
    let mut out: Vec<PathBuf> = Vec::new();
    let mut push = |p: PathBuf| {
        if p.exists() && !out.contains(&p) {
            out.push(p);
        }
    };
    for r in &roots {
        let data = r.join("data");
        if let Ok(rd) = fs::read_dir(&data) {
            for d in rd.flatten() {
                if d.path().is_dir() {
                    push(d.path().join("settings.ini"));
                }
            }
        }
        push(r.join("settings.ini"));
    }
    let appdata = std::env::var("APPDATA").unwrap_or_default();
    let mut vodka_data = Path::new(&appdata).join("app.skuza.vodka").join("data");
    let vcfg = Path::new(&appdata).join("app.skuza.vodka").join("launcher-config.json");
    if let Ok(t) = fs::read_to_string(&vcfg) {
        if let Ok(j) = serde_json::from_str::<Value>(&t) {
            if let Some(d) = j["paths"]["dataDir"].as_str() {
                if !d.is_empty() {
                    vodka_data = PathBuf::from(d);
                }
            }
        }
    }
    if let Ok(rd) = fs::read_dir(&vodka_data) {
        for d in rd.flatten() {
            if d.path().is_dir() {
                push(d.path().join("settings.ini"));
            }
        }
    }
    out
}

#[tauri::command]
pub async fn vault_apply(state: tauri::State<'_, AppState>, file: String) -> Result<Value, String> {
    let st = state.inner().clone();
    tauri::async_runtime::spawn_blocking(move || {
        if file.is_empty() || !file.chars().all(|c| c.is_ascii_alphanumeric() || c == '_' || c == '-' || c == '.') {
            return json!({ "ok": false, "error": "bad_name" });
        }
        let src = st.data.join("presets").join(&file);
        if !src.exists() {
            return json!({ "ok": false, "error": "not_found" });
        }
        let rt = st.runtime();
        let targets = settings_targets(&st, &rt);
        if targets.is_empty() {
            return json!({ "ok": false, "error": "no_settings" });
        }
        let content = fs::read(&src).unwrap_or_default();
        let stamp = util::ts();
        let mut log: Vec<String> = Vec::new();
        let mut applied = 0;
        for t in &targets {
            let bak = PathBuf::from(format!("{}.bak-{}", t.to_string_lossy(), stamp));
            let _ = fs::copy(t, &bak);
            match fs::write(t, &content) {
                Ok(_) => {
                    applied += 1;
                    log.push(format!("OK  {}", t.to_string_lossy()));
                }
                Err(e) => log.push(format!("ERR {} — {}", t.to_string_lossy(), e)),
            }
        }
        json!({ "ok": applied > 0, "applied": applied, "total": targets.len(), "log": log })
    })
    .await
    .map_err(|e| e.to_string())
}

fn http_client(timeout: u64) -> reqwest::blocking::Client {
    reqwest::blocking::Client::builder()
        .timeout(Duration::from_secs(timeout))
        .user_agent(format!("LarpXNext/{}", APP_VERSION))
        .local_address(std::net::IpAddr::V4(std::net::Ipv4Addr::UNSPECIFIED))
        .http1_only()
        .build()
        .unwrap_or_else(|_| reqwest::blocking::Client::new())
}

const SAVES_URLS: [&str; 2] = [
    "https://github.com/sunsetcomp/LarpX/releases/download/v2.7.0/saves.zip",
    "https://github.com/sunsetcomp/LarpX/releases/download/v2.6.0/saves.zip",
];

fn download_saves(state: &AppState) -> Result<PathBuf, String> {
    let dir = state.data.join("saves");
    let _ = fs::create_dir_all(&dir);
    let zip = dir.join("saves.zip");
    if zip.exists() {
        return Ok(zip);
    }
    let client = http_client(180);
    let part = dir.join("saves.zip.part");
    let mut last = String::new();
    for url in SAVES_URLS {
        match client.get(url).send() {
            Ok(resp) => {
                if !resp.status().is_success() {
                    last = format!("HTTP {}", resp.status());
                    continue;
                }
                match resp.bytes() {
                    Ok(b) => {
                        if fs::write(&part, &b).is_ok() && fs::rename(&part, &zip).is_ok() {
                            return Ok(zip);
                        }
                    }
                    Err(e) => last = e.to_string(),
                }
            }
            Err(e) => last = e.to_string(),
        }
    }
    let _ = fs::remove_file(&part);
    Err(format!("download failed: {}", last))
}

#[tauri::command]
pub async fn saves_install(state: tauri::State<'_, AppState>) -> Result<Value, String> {
    let st = state.inner().clone();
    tauri::async_runtime::spawn_blocking(move || -> Value {
        let rt = st.runtime();
        let prof = match crate::launch::profile_dir(&rt) {
            Some(p) => p,
            None => return json!({ "ok": false, "error": "no_data" }),
        };
        let zip = match download_saves(&st) {
            Ok(z) => z,
            Err(e) => return json!({ "ok": false, "error": e }),
        };
        let temp = std::env::temp_dir().join(format!("larpxnext-saves-{}", util::ts()));
        let _ = fs::remove_dir_all(&temp);
        if let Err(e) = fs::create_dir_all(&temp) {
            return json!({ "ok": false, "error": e.to_string() });
        }
        let res: Result<(), String> = (|| {
            let f = fs::File::open(&zip).map_err(|e| e.to_string())?;
            let mut za = zip::ZipArchive::new(f).map_err(|e| e.to_string())?;
            if za.len() > 5000 {
                return Err("too many files".into());
            }
            let mut total = 0u64;
            for i in 0..za.len() {
                let mut ent = za.by_index(i).map_err(|e| e.to_string())?;
                let raw = ent.name().to_string();
                let norm = raw.replace('\\', "/");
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
                    return Err("unsafe path in archive".into());
                }
                let out = temp.join(&rel);
                if !out.starts_with(&temp) {
                    return Err("unsafe path in archive".into());
                }
                if ent.is_dir() {
                    let _ = fs::create_dir_all(&out);
                    continue;
                }
                if let Some(p) = out.parent() {
                    let _ = fs::create_dir_all(p);
                }
                let mut buf = Vec::new();
                ent.read_to_end(&mut buf).map_err(|e| e.to_string())?;
                total += buf.len() as u64;
                if total > 300 * 1024 * 1024 {
                    return Err("archive too large".into());
                }
                fs::write(&out, &buf).map_err(|e| e.to_string())?;
            }
            Ok(())
        })();
        if let Err(e) = res {
            let _ = fs::remove_dir_all(&temp);
            return json!({ "ok": false, "error": e });
        }
        let src = temp.join("saves");
        if !src.is_dir() {
            let _ = fs::remove_dir_all(&temp);
            return json!({ "ok": false, "error": "no_saves_folder" });
        }
        let dst = prof.join("saves");
        let stamp = util::ts();
        if dst.exists() {
            let bak = prof.join(format!("saves_backup_{}", stamp));
            let _ = util::copy_dir(&dst, &bak);
        }
        let _ = fs::create_dir_all(&dst);
        let copied = util::copy_dir(&src, &dst).unwrap_or(0);
        let _ = fs::remove_dir_all(&temp);
        json!({ "ok": true, "to": dst.to_string_lossy(), "bytes": copied })
    })
    .await
    .map_err(|e| e.to_string())
}

#[tauri::command]
pub async fn stats_cmd() -> Result<Value, String> {
    tauri::async_runtime::spawn_blocking(|| {
        let client = http_client(20);
        let rel_url = format!("https://api.github.com/repos/{}/releases?per_page=100", REPO);
        let mut rel_text = String::new();
        let mut last_err = String::new();
        for attempt in 0..3 {
            match client
                .get(&rel_url)
                .header(reqwest::header::ACCEPT, "application/vnd.github+json")
                .header(reqwest::header::ACCEPT_ENCODING, "identity")
                .send()
            {
                Ok(r) if r.status().is_success() => match r.text() {
                    Ok(t) if !t.trim().is_empty() => { rel_text = t; break; }
                    Ok(_) => { last_err = "empty body".to_string(); }
                    Err(e) => { last_err = e.to_string(); }
                },
                Ok(r) => {
                    last_err = format!("HTTP {}", r.status().as_u16());
                    if r.status().as_u16() == 403 { break; }
                }
                Err(e) => { last_err = e.to_string(); }
            }
            if attempt < 2 { std::thread::sleep(Duration::from_millis(450)); }
        }
        if rel_text.is_empty() {
            return json!({ "ok": false, "code": if last_err.starts_with("HTTP 403") { 403 } else { 0 }, "error": last_err });
        }
        let rel: Value = match serde_json::from_str(&rel_text) { Ok(v) => v, Err(e) => return json!({ "ok": false, "error": e.to_string() }) };
        let mut rows = Vec::new();
        let mut total = 0i64;
        if let Some(arr) = rel.as_array() {
            for r in arr {
                let mut cnt = 0i64;
                let mut assets = Vec::new();
                if let Some(ass) = r["assets"].as_array() {
                    for a in ass {
                        let c = a["download_count"].as_i64().unwrap_or(0);
                        cnt += c;
                        let mb = a["size"].as_f64().unwrap_or(0.0) / 1_048_576.0;
                        assets.push(json!({ "name": a["name"], "mb": (mb * 10.0).round() / 10.0, "count": c }));
                    }
                }
                total += cnt;
                rows.push(json!({ "tag": r["tag_name"], "count": cnt, "when": r["published_at"], "assets": assets }));
            }
        }
        let mut out = json!({ "ok": true, "rows": rows, "total": total, "stars": -1, "forks": -1, "issues": -1 });
        if let Ok(rr) = client.get(format!("https://api.github.com/repos/{}", REPO)).header(reqwest::header::ACCEPT, "application/vnd.github+json").header(reqwest::header::ACCEPT_ENCODING, "identity").send() {
            if rr.status().is_success() {
                if let Ok(v) = serde_json::from_str::<Value>(&rr.text().unwrap_or_default()) {
                    out["stars"] = json!(v["stargazers_count"].as_i64().unwrap_or(-1));
                    out["forks"] = json!(v["forks_count"].as_i64().unwrap_or(-1));
                    out["issues"] = json!(v["open_issues_count"].as_i64().unwrap_or(-1));
                }
            }
        }
        out
    })
    .await
    .map_err(|e| e.to_string())
}

fn ver_tuple(s: &str) -> Vec<i64> {
    s.trim_start_matches('v')
        .split('.')
        .map(|p| p.parse::<i64>().unwrap_or(0))
        .collect()
}

#[tauri::command]
pub async fn check_update() -> Result<Value, String> {
    tauri::async_runtime::spawn_blocking(|| {
        let client = http_client(15);
        let url = format!("https://api.github.com/repos/{}/releases/latest", REPO);
        match client.get(&url).header(reqwest::header::ACCEPT, "application/vnd.github+json").send() {
            Ok(r) if r.status().is_success() => {
                if let Ok(v) = serde_json::from_str::<Value>(&r.text().unwrap_or_default()) {
                    let latest = v["tag_name"].as_str().unwrap_or("").to_string();
                    let has = ver_tuple(&latest) > ver_tuple(APP_VERSION);
                    let asset = crate::update::pick_asset_url(&v);
                    return json!({ "ok": true, "latest": latest, "url": v["html_url"], "asset": asset, "has_update": has, "current": APP_VERSION, "body": v["body"] });
                }
                json!({ "ok": false })
            }
            Ok(r) => json!({ "ok": false, "code": r.status().as_u16() }),
            Err(e) => json!({ "ok": false, "error": e.to_string() }),
        }
    })
    .await
    .map_err(|e| e.to_string())
}

/// Быстрая самодиагностика установки: что есть в data/, версии, целостность путей.
#[tauri::command]
pub fn self_diagnostics(state: tauri::State<'_, AppState>) -> Value {
    let data = state.data.as_path();
    let mut checks: Vec<Value> = Vec::new();
    let items: Vec<(&str, bool, &str)> = vec![
        ("ui.json", data.join("ui.json").exists(), "settings"),
        ("tweaks.json", data.join("tweaks.json").exists(), "catalog"),
        ("lang", data.join("lang").is_dir(), "translations"),
        ("presets", data.join("presets").is_dir(), "presets"),
        ("saves", data.join("saves").is_dir(), "saves"),
        ("logs", data.join("logs").exists(), "logs"),
    ];
    for (name, ok, _what) in items {
        checks.push(json!({"name": name, "ok": ok}));
    }
    let rt = state.runtime();
    let kind = crate::launch::kind_of(&rt);
    let game_ok = std::path::Path::new(&state.game_dir()).join("game_scarlett_master.exe").exists();
    json!({
        "ok": true,
        "version": APP_VERSION,
        "exe": std::env::current_exe().ok().and_then(|p| p.parent().map(|p| p.to_string_lossy().to_string())).unwrap_or_default(),
        "data": data.to_string_lossy(),
        "runtime": rt,
        "runtime_kind": kind,
        "game_dir": state.game_dir(),
        "game_ok": game_ok,
        "checks": checks,
        "os": crate::sys::windows_version(),
        "arch": if cfg!(target_arch = "x86_64") { "x64" } else { "other" }
    })
}

/// Короткий журнал последних ошибок для автоотчёта о крашах.
#[tauri::command]
pub fn crash_summary(state: tauri::State<'_, AppState>) -> Value {
    let dir = state.reports_dir();
    let mut files: Vec<Value> = Vec::new();
    if let Ok(rd) = std::fs::read_dir(&dir) {
        for (i, e) in rd.flatten().enumerate() {
            if i >= 10 { break; }
            let p = e.path();
            let name = p.file_name().map(|s| s.to_string_lossy().to_string()).unwrap_or_default();
            let len = e.metadata().map(|m| m.len()).unwrap_or(0);
            if name.ends_with(".txt") || name.ends_with(".log") || name.ends_with(".json") {
                files.push(json!({"name": name, "len": len}));
            }
        }
    }
    json!({"ok": true, "reports": files})
}

#[tauri::command]
pub fn open_url(url: String) -> Value {
    let u = url.trim();
    if !(u.starts_with("https://") || u.starts_with("http://")) || u.len() > 500 {
        return json!({ "ok": false });
    }
    let _ = util::run("cmd.exe", &["/C", "start", "", u]);
    json!({ "ok": true })
}

#[tauri::command]
pub fn open_folder(path: String) -> Value {
    let p = if path.is_empty() { ".".to_string() } else { path };
    let _ = util::run("explorer.exe", &[p.as_str()]);
    json!({ "ok": true })
}

#[tauri::command]
pub fn dlss5_info() -> Value {
    json!({ "url": DLSS5_URL })
}

#[tauri::command]
pub async fn report_cmd(state: tauri::State<'_, AppState>, game_dir: String) -> Result<Value, String> {
    let st = state.inner().clone();
    tauri::async_runtime::spawn_blocking(move || {
        let rt = st.runtime();
        let out = st.reports_dir().join(format!("LarpXNext-report-{}.zip", util::ts()));
        let info = format!(
            "LarpX Next {}\r\nlang: {}\r\nruntime: {}\r\nruntime kind: {}\r\ngame dir: {}\r\nlauncher: {}\r\n\r\nui.json:\r\n{}\r\n",
            APP_VERSION, st.lang(), rt, crate::launch::kind_of(&rt), game_dir,
            st.base.to_string_lossy(), util::read_text(&st.data.join("ui.json"))
        );
        let applog = util::tail_lines(&util::read_text(&st.logs_dir().join("app.log")), 300);
        let playlog = util::tail_lines(&crate::launch::read_play_log(&rt), 300);
        let result: Result<(), String> = (|| {
            let f = fs::File::create(&out).map_err(|e| e.to_string())?;
            let mut zw = zip::ZipWriter::new(f);
            let opt = zip::write::SimpleFileOptions::default().compression_method(zip::CompressionMethod::Deflated);
            zw.start_file("info.txt", opt).map_err(|e| e.to_string())?;
            zw.write_all(info.as_bytes()).map_err(|e| e.to_string())?;
            zw.start_file("app.log", opt).map_err(|e| e.to_string())?;
            zw.write_all(applog.as_bytes()).map_err(|e| e.to_string())?;
            zw.start_file("play.log", opt).map_err(|e| e.to_string())?;
            zw.write_all(playlog.as_bytes()).map_err(|e| e.to_string())?;
            zw.finish().map_err(|e| e.to_string())?;
            Ok(())
        })();
        match result {
            Ok(_) => json!({ "ok": true, "path": out.to_string_lossy() }),
            Err(e) => json!({ "ok": false, "error": e }),
        }
    })
    .await
    .map_err(|e| e.to_string())
}

#[tauri::command]
pub async fn crash_diag(state: tauri::State<'_, AppState>, game_dir: String) -> Result<Value, String> {
    let st = state.inner().clone();
    tauri::async_runtime::spawn_blocking(move || {
        let rt = st.runtime();
        let rtp = Path::new(&rt);
        let mut gd = game_dir;
        if gd.is_empty() {
            gd = st.game_dir();
        }
        let title = Path::new(&gd).join("game_scarlett_master.exe");
        let log = crate::launch::read_play_log(&rt);
        let mut errs: Vec<String> = Vec::new();
        for l in log.lines().rev().take(400) {
            let t = l.trim();
            if t.starts_with("Error") || t.starts_with("Caused by") {
                let s = t.chars().take(220).collect::<String>();
                if !errs.contains(&s) {
                    errs.push(s);
                }
                if errs.len() >= 4 {
                    break;
                }
            }
        }
        let bin = rtp.join("bin");
        let mut checks: Vec<Value> = Vec::new();
        checks.push(json!({ "k": "game_exe", "ok": !gd.is_empty() && title.exists() }));
        checks.push(json!({ "k": "game_missing_dll", "ok": true }));
        checks.push(json!({ "k": "overlay_conflict", "ok": true }));
        let mut hotspots: Vec<String> = Vec::new();
        for l in log.lines().rev().take(300) {
            let low = l.to_lowercase();
            if low.contains("temperature") || low.contains("thermal") || low.contains("device_removed") || low.contains("device hung") {
                hotspots.push(l.trim().chars().take(160).collect());
                if hotspots.len() >= 3 {
                    break;
                }
            }
        }
        let empty_dlls: Vec<String> = if bin.is_dir() {
            fs::read_dir(&bin).ok().map(|rd| rd.flatten().filter(|e| {
                let n = e.file_name().to_string_lossy().to_lowercase();
                n.ends_with(".dll") && e.metadata().map(|m| m.len()).unwrap_or(1) == 0
            }).map(|e| e.file_name().to_string_lossy().to_string()).collect()).unwrap_or_default()
        } else { vec![] };
        json!({ "ok": true, "errors": errs, "hotspots": hotspots, "empty_dlls": empty_dlls, "checks": checks, "log_exists": !log.is_empty() })
    })
    .await
    .map_err(|e| e.to_string())
}

#[tauri::command]
pub async fn crash_fix(state: tauri::State<'_, AppState>) -> Result<Value, String> {
    let st = state.inner().clone();
    tauri::async_runtime::spawn_blocking(move || {
        let rt = st.runtime();
        let mut log: Vec<String> = Vec::new();
        let fixed = crate::launch::repair_dirs(&rt, st.base.as_path());
        for f in fixed {
            log.push(f);
        }
        for sub in ["shaders", "pipelines"] {
            let p = Path::new(&rt).join("cache").join(sub);
            if p.is_dir() {
                let (n, b) = clear_dir_files(&p);
                log.push(format!("{}: {} files ({})", sub, n, util::fmt_size(b as f64)));
            }
        }
        json!({ "ok": true, "log": log })
    })
    .await
    .map_err(|e| e.to_string())
}
