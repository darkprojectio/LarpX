use crate::state::AppState;
use crate::tweaks;
use crate::util;
use serde_json::{json, Map, Value};
use std::collections::HashSet;
use std::fs;
use std::path::Path;

pub const BOOST_SAFE: &[&str] = &[
    "lively", "lively wallpaper", "widgetboard", "steamwebhelper", "steam", "copilotapp", "mpv",
    "happ", "razerappengine", "cefsharp.browsersubprocess", "telegram", "discordptb",
    "msedgewebview2", "msedge",
];

fn tasklist() -> Vec<(String, u32, f64)> {
    let out = util::run_text("tasklist", &["/FO", "CSV", "/NH"]);
    let mut res = Vec::new();
    for line in out.lines() {
        let line = line.trim();
        if !line.starts_with('"') {
            continue;
        }
        let f: Vec<&str> = line.split("\",\"").collect();
        if f.len() < 5 {
            continue;
        }
        let name = f[0].trim_matches('"').to_string();
        let pid = f[1].trim_matches('"').parse::<u32>().unwrap_or(0);
        let memtxt: String = f[4]
            .chars()
            .filter(|c| c.is_ascii_digit())
            .collect();
        let kb = memtxt.parse::<f64>().unwrap_or(0.0);
        res.push((name, pid, kb / 1024.0));
    }
    res
}

pub fn list_processes() -> Vec<(String, u32, f64)> {
    let mut v = tasklist();
    v.sort_by(|a, b| b.2.partial_cmp(&a.2).unwrap_or(std::cmp::Ordering::Equal));
    v
}

#[tauri::command]
pub fn processes_cmd() -> Value {
    let v: Vec<Value> = list_processes()
        .into_iter()
        .filter(|(n, _, mb)| *mb >= 8.0 && !n.eq_ignore_ascii_case("system idle process"))
        .take(45)
        .map(|(name, pid, mb)| json!({ "name": name, "pid": pid, "mb": mb.round() as i64 }))
        .collect();
    json!({ "items": v })
}

pub fn gpu_info() -> Value {
    let smi = "C:\\Windows\\System32\\nvidia-smi.exe";
    let out = util::run(
        smi,
        &[
            "--query-gpu=name,memory.total,memory.used,utilization.gpu,temperature.gpu",
            "--format=csv,noheader,nounits",
        ],
    );
    if let Ok(o) = out {
        let t = String::from_utf8_lossy(&o.stdout).to_string();
        let line = t.lines().next().unwrap_or("").trim().to_string();
        let p: Vec<&str> = line.split(',').map(|s| s.trim()).collect();
        if p.len() >= 5 {
            let total: f64 = p[1].parse().unwrap_or(0.0);
            let used: f64 = p[2].parse().unwrap_or(0.0);
            return json!({
                "ok": true, "name": p[0],
                "vram_gb": ((total / 1024.0) * 10.0).round() / 10.0,
                "vram_total_mb": total.round() as i64,
                "vram_used_gb": ((used / 1024.0) * 100.0).round() / 100.0,
                "util": p[3].parse::<f64>().unwrap_or(-1.0),
                "temp": p[4].parse::<f64>().unwrap_or(-1.0)
            });
        }
    }
    json!({ "ok": false, "name": "", "vram_gb": 0.0, "vram_used_gb": 0.0, "vram_total_mb": 0, "util": -1.0, "temp": -1.0 })
}

/// Версия Windows из реестра: например "Windows 11 (10.0.26100)".
pub fn windows_version() -> String {
    let out = util::run_text("cmd.exe", &["/C", "ver"]);
    let s = out.trim();
    let num = s
        .split_whitespace()
        .find(|w| w.chars().next().map(|c| c.is_ascii_digit()).unwrap_or(false))
        .map(|w| w.trim_end_matches(']').to_string())
        .unwrap_or_default();
    let build: i64 = num.split('.').nth(2).and_then(|b| b.parse().ok()).unwrap_or(0);
    let name = if build >= 22000 { "Windows 11" } else if build > 0 { "Windows 10" } else { "Windows" };
    if num.is_empty() { name.to_string() } else { format!("{} ({})", name, num) }
}

fn memory_mb() -> (f64, f64) {
    use windows::Win32::System::SystemInformation::{GlobalMemoryStatusEx, MEMORYSTATUSEX};
    unsafe {
        let mut m = MEMORYSTATUSEX { dwLength: std::mem::size_of::<MEMORYSTATUSEX>() as u32, ..Default::default() };
        if GlobalMemoryStatusEx(&mut m).is_ok() {
            let total = m.ullTotalPhys as f64 / 1_048_576.0;
            let used = (m.ullTotalPhys - m.ullAvailPhys) as f64 / 1_048_576.0;
            return (total, used);
        }
    }
    (0.0, 0.0)
}

fn ft(v: windows::Win32::Foundation::FILETIME) -> u64 {
    ((v.dwHighDateTime as u64) << 32) | (v.dwLowDateTime as u64)
}

fn cpu_pct() -> f64 {
    use windows::Win32::Foundation::FILETIME;
    use windows::Win32::System::Threading::GetSystemTimes;
    unsafe {
        let mut i1 = FILETIME::default();
        let mut k1 = FILETIME::default();
        let mut u1 = FILETIME::default();
        if GetSystemTimes(Some(&mut i1), Some(&mut k1), Some(&mut u1)).is_err() {
            return -1.0;
        }
        std::thread::sleep(std::time::Duration::from_millis(160));
        let mut i2 = FILETIME::default();
        let mut k2 = FILETIME::default();
        let mut u2 = FILETIME::default();
        if GetSystemTimes(Some(&mut i2), Some(&mut k2), Some(&mut u2)).is_err() {
            return -1.0;
        }
        let idle = ft(i2).saturating_sub(ft(i1));
        let kern = ft(k2).saturating_sub(ft(k1));
        let user = ft(u2).saturating_sub(ft(u1));
        let total = kern + user;
        if total == 0 {
            return 0.0;
        }
        let busy = total.saturating_sub(idle) as f64 / total as f64 * 100.0;
        (busy * 10.0).round() / 10.0
    }
}

#[tauri::command]
pub fn system_info() -> Value {
    let (ran_total, ram_used) = memory_mb();
    let gpu = gpu_info();
    json!({
        "cpu_pct": cpu_pct(),
        "ram_total_gb": ((ran_total / 1024.0) * 10.0).round() / 10.0,
        "ram_used_gb": ((ram_used / 1024.0) * 10.0).round() / 10.0,
        "gpu": gpu
    })
}

/// Лёгкий срез для оверлея и игрового мониторинга: CPU/RAM без отдельного вызова nvidia-smi.
#[tauri::command]
pub fn quick_metrics() -> Value {
    let (total, used) = memory_mb();
    json!({
        "cpu": cpu_pct(),
        "ram_used": ((used / 1024.0) * 10.0).round() / 10.0,
        "ram_total": ((total / 1024.0) * 10.0).round() / 10.0
    })
}

pub fn overlay_defs() -> Vec<(&'static str, &'static str, Vec<&'static str>)> {
    vec![
        ("discord", "Discord", vec!["discord", "discordptb", "discordcanary"]),
        ("nvidia", "NVIDIA App / GeForce", vec!["nvidia app", "nvidia app helper", "nvidia overlay", "nvidia share", "nvidia web helper", "nvsphelper64", "nvidia geforce experience"]),
        ("gamebar", "Xbox Game Bar", vec!["gamebar", "gamebarftserver", "xboxgamebarwidgets", "gamebarelevatedserver"]),
        ("rtss", "RivaTuner / Afterburner", vec!["rtss", "rtsshlp64", "msiafterburner"]),
        ("obs", "OBS / capture", vec!["obs64", "obs32"]),
    ]
}

#[tauri::command]
pub fn overlays_scan() -> Value {
    let procs = tasklist();
    let mut map: std::collections::HashMap<String, Vec<u32>> = std::collections::HashMap::new();
    for (n, p, _) in procs {
        let key = n.trim_end_matches(".exe").trim_end_matches(".EXE").to_lowercase();
        map.entry(key).or_default().push(p);
    }
    let mut arr = Vec::new();
    for (id, label, names) in overlay_defs() {
        let mut hits: Vec<Value> = Vec::new();
        for n in &names {
            if let Some(pids) = map.get(*n) {
                for p in pids {
                    hits.push(json!({ "name": format!("{}.exe", n), "pid": p }));
                }
            }
        }
        arr.push(json!({ "id": id, "label": label, "hits": hits, "running": !hits.is_empty() }));
    }
    json!({ "items": arr })
}

#[tauri::command]
pub fn overlays_disable(ids: Vec<String>) -> Value {
    let procs = tasklist();
    let mut closed: HashSet<String> = HashSet::new();
    for (id, _, names) in overlay_defs() {
        if !ids.contains(&id.to_string()) {
            continue;
        }
        for (n, pid, _) in &procs {
            let base = n.trim_end_matches(".exe").to_lowercase();
            if names.contains(&base.as_str()) {
                let pid_s = pid.to_string(); let _ = util::run("taskkill.exe", &["/PID", &pid_s, "/F"]);
                closed.insert(n.clone());
            }
        }
    }
    json!({ "closed": closed.into_iter().collect::<Vec<String>>() })
}

#[tauri::command]
pub fn vram_candidates() -> Value {
    let procs = list_processes();
    let mut items = Vec::new();
    let mut sum_mb = 0i64;
    for (n, pid, mb) in procs {
        let base = n.trim_end_matches(".exe").trim_end_matches(".EXE").to_lowercase();
        if BOOST_SAFE.contains(&base.as_str()) && mb >= 30.0 && base != "steam" {
            sum_mb += mb as i64;
            items.push(json!({ "pid": pid, "name": n, "mb": mb.round() as i64 }));
        }
    }
    json!({ "items": items, "total_mb": sum_mb })
}

#[tauri::command]
pub fn close_pids(pids: Vec<i64>) -> Value {
    let procs = tasklist();
    let mut freed = 0i64;
    let mut names: Vec<String> = Vec::new();
    for (n, pid, mb) in &procs {
        if pids.contains(&(*pid as i64)) {
            let pid_s = pid.to_string(); let _ = util::run("taskkill.exe", &["/PID", &pid_s, "/F"]);
            freed += *mb as i64;
            names.push(n.clone());
        }
    }
    json!({ "closed": names.len(), "freed_mb": freed, "names": names })
}

pub fn set_vodka_rt_off() -> Value {
    let appdata = std::env::var("APPDATA").unwrap_or_default();
    let cfg = Path::new(&appdata).join("app.skuza.vodka").join("launcher-config.json");
    if !cfg.exists() {
        return json!({ "ok": false, "error": "no_config" });
    }
    if let Ok(txt) = fs::read_to_string(&cfg) {
        let _ = fs::copy(&cfg, cfg.with_extension("json.bak-larpx"));
        if let Ok(mut j) = serde_json::from_str::<Value>(&txt) {
            let old = j["launch"]["rt"].as_str().unwrap_or("").to_string();
            if old == "off" {
                return json!({ "ok": true, "already": true, "old": old });
            }
            j["launch"]["rt"] = json!("off");
            if let Ok(out) = serde_json::to_string_pretty(&j) {
                let _ = fs::write(&cfg, out);
                return json!({ "ok": true, "already": false, "old": old });
            }
        }
    }
    json!({ "ok": false, "error": "parse" })
}

#[tauri::command]
pub fn vodka_rt_off_cmd() -> Value {
    set_vodka_rt_off()
}

#[tauri::command]
pub async fn turbo_cmd(state: tauri::State<'_, AppState>, game_dir: String, close_apps: bool) -> Result<Value, String> {
    let st = state.inner().clone();
    tauri::async_runtime::spawn_blocking(move || {
        let rt = st.runtime();
        let mut actions: Vec<String> = Vec::new();
        let new_prof = json!({
            "profile": "s", "fps": "60", "budget": 2200,
            "upscaler": "dlss", "mode": "performance", "fg": "2x", "gen": "dlss",
            "reflex": "boost", "tex": "2 levels down", "res": "default"
        });
        if !rt.is_empty() {
            crate::launch::write_profile_impl(&st, &rt, &new_prof);
        }
        actions.push("preset".into());

        let pairs: [(&str, &str, &str, i64); 6] = [
            ("HKCU:\\Software\\Microsoft\\GameBar", "AllowAutoGameMode", "DWORD", 1),
            ("HKCU:\\Software\\Microsoft\\GameBar", "AutoGameModeEnabled", "DWORD", 1),
            ("HKCU:\\Software\\Microsoft\\GameBar", "ShowStartupPanel", "DWORD", 0),
            ("HKCU:\\System\\GameConfigStore", "GameDVR_Enabled", "DWORD", 0),
            ("HKCU:\\System\\GameConfigStore", "GameDVR_FSEBehaviorMode", "DWORD", 2),
            ("HKCU:\\Control Panel\\Desktop", "Win32PrioritySeparation", "DWORD", 38),
        ];
        let bk = st.backup_dir().join("turbo-backup.json");
        let mut saved: Map<String, Value> = fs::read_to_string(&bk)
            .ok()
            .and_then(|s| serde_json::from_str::<Value>(&s).ok())
            .and_then(|v| v.as_object().cloned())
            .unwrap_or_default();
        let mut applied = 0;
        for (path, name, kind, val) in pairs {
            let full = tweaks::norm_key(path);
            let key = format!("{}\\{}", full, name);
            if !saved.contains_key(&key) {
                match tweaks::reg_query(&full, name) {
                    Some((k, v)) => {
                        saved.insert(key.clone(), json!({ "kind": k, "value": v }));
                    }
                    None => {
                        saved.insert(key.clone(), Value::Null);
                    }
                }
            }
            if tweaks::reg_set(&full, name, kind, &val.to_string()) {
                applied += 1;
            }
        }
        let _ = fs::write(&bk, serde_json::to_string_pretty(&Value::Object(saved)).unwrap_or_default());
        actions.push(format!("tweaks:{}/{}", applied, 6));

        if crate::launch::kind_of(&rt) == "vodka" {
            let r = set_vodka_rt_off();
            if r["ok"].as_bool().unwrap_or(false) {
                actions.push("vodka_rt".into());
            }
        }
        let mut closed = 0;
        if close_apps {
            let procs = list_processes();
            for (n, pid, mb) in procs {
                let base = n.trim_end_matches(".exe").trim_end_matches(".EXE").to_lowercase();
                if BOOST_SAFE.contains(&base.as_str()) && mb >= 30.0 {
                    let pid_s = pid.to_string(); let _ = util::run("taskkill.exe", &["/PID", &pid_s, "/F"]);
                    closed += 1;
                }
            }
            actions.push(format!("apps:{}", closed));
        }
        crate::launch::set_game_priority();
        actions.push("priority".into());
        json!({ "ok": true, "actions": actions, "profile": new_prof, "game_dir": game_dir })
    })
    .await
    .map_err(|e| e.to_string())
}
