use crate::state::AppState;
use crate::util;
use serde_json::{json, Value};
use std::collections::HashSet;
use std::fs;
use std::path::{Path, PathBuf};
use std::os::windows::process::CommandExt;
use std::process::{Command, Stdio};

const SKIP_DIRS: &[&str] = &[
    "windows", "programdata", "$recycle.bin", "system volume information", "recovery",
    "perflogs", "appdata", "windowsapps", "node_modules", ".git", ".cache", "users",
    "driverstore", "winsxs", "program files", "program files (x86)", "common files",
    "windows.old", "$windows.~bt", "$windows.~ws", "onedrive", "yandex.disk", "dropbox", "msocache",
    "boot", "efi", "config.msi", "documents and settings", "application data", "local settings",
    "intel", "amd", "nvidia", "temp", "tmp", "inetcache", "temporary internet files", "packages",
    "cache", "data", "logs", "shaders", "pipelines", "dlss", "fsr", "streamline", "webview",
    "target", "dist",
];

const HINT_NAMES: &[&str] = &[
    "larp", "larpcity", "cnf", "cnf-larp", "vodka", "pivo", "gta", "gta6", "gta vi", "recomp",
    "rockstar", "game", "games", "port", "ports", "whiskey", "gimzzy", "clancy", "insaneramzes",
];

fn leaf(p: &Path) -> String {
    p.file_name()
        .and_then(|s| s.to_str())
        .unwrap_or("")
        .to_string()
}

fn is_reparse(entry: &fs::DirEntry) -> bool {
    if let Ok(ft) = entry.file_type() {
        if ft.is_symlink() {
            return true;
        }
    }
    #[cfg(windows)]
    {
        use std::os::windows::fs::MetadataExt;
        if let Ok(md) = entry.metadata() {
            if md.file_attributes() & 0x400 != 0 {
                return true;
            }
        }
    }
    false
}

fn hint_rank(name: &str) -> u8 {
    let l = name.to_lowercase();
    if HINT_NAMES.iter().any(|h| l == *h || l.starts_with(h)) { 0 } else { 1 }
}

pub fn is_launcher_folder(p: &Path) -> bool {
    let l = leaf(p).to_lowercase();
    l.starts_with("larpx") || l == "larpstarter" || p.join("LarpX.ps1").exists()
}

pub fn kind_of(path: &str) -> &'static str {
    let p = Path::new(path);
    if !p.is_dir() || is_launcher_folder(p) {
        return "none";
    }
    if p.join("vodka-launcher.exe").exists() || p.join("vodka.exe").exists() {
        return "vodka";
    }
    if p.join("bin").join("launch.ps1").exists() {
        return "larp";
    }
    if p.join("bin").join("larp.exe").exists() {
        return "direct";
    }
    "none"
}

fn scan_roots(base: &Path) -> Vec<PathBuf> {
    let mut roots: Vec<PathBuf> = Vec::new();
    let mut push = |p: PathBuf| {
        if !p.as_os_str().is_empty() && p.exists() && !roots.contains(&p) {
            roots.push(p);
        }
    };
    let mut cur = Some(base.to_path_buf());
    for _ in 0..5 {
        if let Some(c) = cur {
            push(c.clone());
            cur = c.parent().map(|p| p.to_path_buf());
        }
    }
    let home = std::env::var("USERPROFILE").unwrap_or_default();
    let public = std::env::var("PUBLIC").unwrap_or_else(|_| "C:\\Users\\Public".to_string());
    let local = std::env::var("LOCALAPPDATA").unwrap_or_else(|_| format!("{}\\AppData\\Local", home));
    for d in [
        format!("{}\\Desktop", home),
        format!("{}\\Downloads", home),
        format!("{}\\Documents", home),
        format!("{}\\Saved Games", home),
        format!("{}\\Desktop", public),
        format!("{}\\Documents", public),
        format!("{}\\Programs", local),
        home.clone(),
    ] {
        push(PathBuf::from(&d));
    }
    for c in b'A'..=b'Z' {
        push(PathBuf::from(format!("{}:\\", c as char)));
    }
    for c in b'C'..=b'Z' {
        for name in ["Games", "Game", "Ports", "Recomp", "GTA"] {
            push(PathBuf::from(format!("{}:\\{}", c as char, name)));
        }
    }
    roots
}

fn copy_base_name(name: &str) -> Option<String> {
    let t = name.trim_end();
    if !t.ends_with(')') {
        return None;
    }
    let open = t.rfind('(')?;
    let inside = &t[open + 1..t.len() - 1];
    if inside.is_empty() || !inside.chars().all(|c| c.is_ascii_digit()) {
        return None;
    }
    let base = t[..open].trim_end();
    if base.is_empty() {
        None
    } else {
        Some(base.to_string())
    }
}

pub fn scan_runners(base: &Path, deep: bool) -> Vec<(String, String, String)> {
    let mut res: Vec<(String, String, String)> = Vec::new();
    let mut seen: HashSet<String> = HashSet::new();
    let home = std::env::var("USERPROFILE").unwrap_or_default().to_lowercase();
    for root in scan_roots(base) {
        let rl = root.to_string_lossy().to_string();
        let low = rl.trim_end_matches('\\').to_lowercase();
        if !seen.contains(&low) {
            let k = kind_of(&rl);
            if k != "none" {
                seen.insert(low.clone());
                res.push((rl.clone(), leaf(&root), k.to_string()));
            }
        }
        let is_drive = rl.len() <= 3;
        let lf = leaf(&root).to_lowercase();
        let (max_depth, budget): (usize, usize) = if is_drive {
            (if deep { 6 } else { 4 }, if deep { 9000 } else { 2200 })
        } else if low == home {
            (if deep { 4 } else { 3 }, if deep { 2500 } else { 900 })
        } else if lf == "desktop" || lf == "downloads" || lf == "documents" || lf == "saved games" {
            (if deep { 6 } else { 4 }, if deep { 3500 } else { 1300 })
        } else if lf == "games" || lf == "game" || lf == "gta" || lf == "ports" || lf == "recomp" || lf == "programs" {
            (if deep { 6 } else { 5 }, if deep { 3500 } else { 1200 })
        } else {
            (if deep { 5 } else { 3 }, if deep { 2200 } else { 600 })
        };
        let mut queue: std::collections::VecDeque<(PathBuf, usize)> = std::collections::VecDeque::new();
        queue.push_back((root, 0));
        let mut visited = 0usize;
        let mut queued: HashSet<String> = HashSet::new();
        while let Some((dir, lvl)) = queue.pop_front() {
            if lvl >= max_depth || visited >= budget {
                continue;
            }
            let kids = match fs::read_dir(&dir) {
                Ok(r) => r,
                Err(_) => continue,
            };
            for k in kids.flatten() {
                let is_dir = k.file_type().map(|ft| ft.is_dir()).unwrap_or(false);
                if !is_dir || is_reparse(&k) {
                    continue;
                }
                visited += 1;
                if visited > budget {
                    break;
                }
                let kp = k.path();
                let kl = leaf(&kp).to_lowercase();
                if SKIP_DIRS.contains(&kl.as_str()) || kl.starts_with("larpx") {
                    continue;
                }
                let qkey = kp.to_string_lossy().to_lowercase();
                if !queued.insert(qkey.clone()) {
                    continue;
                }
                let ks = kp.to_string_lossy().to_string();
                let kind = kind_of(&ks);
                if kind != "none" {
                    let skey = ks.trim_end_matches('\\').to_lowercase();
                    if seen.insert(skey) {
                        res.push((ks, leaf(&kp), kind.to_string()));
                    }
                } else if hint_rank(&kl) == 0 {
                    queue.push_front((kp, lvl + 1));
                } else {
                    queue.push_back((kp, lvl + 1));
                }
            }
        }
    }
    // Drop duplicate copies like "vodka-win64 (2)" when the original folder is also found.
    let found_paths: HashSet<String> = res
        .iter()
        .map(|(p, _, _)| p.trim_end_matches('\\').to_lowercase())
        .collect();
    res.retain(|(p, name, _)| {
        let base = match copy_base_name(name) {
            Some(b) => b,
            None => return true,
        };
        let parent = Path::new(p)
            .parent()
            .map(|x| x.to_string_lossy().to_lowercase())
            .unwrap_or_default();
        let orig = format!(
            "{}\\{}",
            parent.trim_end_matches('\\'),
            base.to_lowercase()
        );
        !found_paths.contains(&orig)
    });
    res.sort_by_key(|(p, _, k)| {
        let pl = p.to_lowercase();
        let kl = leaf(Path::new(p)).to_lowercase();
        if kl == "larp" || pl.ends_with("\\larp") { 0 } else if pl.contains("cnf") { 1 } else if *k == "vodka" { 2 } else { 3 }
    });
    res
}
pub fn find_game_dir_impl(state: &AppState) -> String {
    let mut hints: Vec<PathBuf> = Vec::new();
    let add = |p: PathBuf, hints: &mut Vec<PathBuf>| {
        if !p.as_os_str().is_empty() && p.exists() && p.is_dir() && !hints.contains(&p) {
            hints.push(p);
        }
    };
    let gd = state.game_dir();
    add(PathBuf::from(gd), &mut hints);
    let base = state.base.as_path();
    for anc in base.ancestors().take(5) {
        add(anc.to_path_buf(), &mut hints);
        add(anc.join("Game"), &mut hints);
        let gg = anc.join("Game").join("Game");
        add(gg, &mut hints);
    }
    let mut runtimes = scan_runners(base, false);
    let cfg_rt = state.runtime();
    if !cfg_rt.is_empty() {
        runtimes.push((cfg_rt, String::new(), String::new()));
    }
    for (rt, _, _) in &runtimes {
        let p = Path::new(rt);
        add(p.to_path_buf(), &mut hints);
        add(p.join("Game"), &mut hints);
        if let Some(par) = p.parent() {
            add(par.to_path_buf(), &mut hints);
            add(par.join("Game"), &mut hints);
            if let Some(gp) = par.parent() {
                add(gp.join("Game"), &mut hints);
            }
        }
        let f = p.join("game-dir.txt");
        if f.exists() {
            for line in util::read_text(&f).lines().take(3) {
                let v = line.trim().trim_matches('"').to_string();
                if !v.is_empty() {
                    add(PathBuf::from(&v), &mut hints);
                }
            }
        }
    }
    let home = std::env::var("USERPROFILE").unwrap_or_default();
    let public = std::env::var("PUBLIC").unwrap_or_else(|_| "C:\\Users\\Public".to_string());
    for d in [
        format!("{}\\Desktop", home),
        format!("{}\\Downloads", home),
        format!("{}\\Documents", home),
        format!("{}\\Desktop", public),
        format!("{}\\Documents", public),
        "C:\\Games".to_string(),
        "D:\\Games".to_string(),
        "E:\\Games".to_string(),
    ] {
        add(PathBuf::from(d), &mut hints);
    }
    for h in &hints {
        if h.join("game_scarlett_master.exe").exists() {
            return h.to_string_lossy().to_string();
        }
        let g = h.join("Game");
        if g.join("game_scarlett_master.exe").exists() {
            return g.to_string_lossy().to_string();
        }
    }
    let mut roots = hints.clone();
    for root in scan_roots(base) {
        if !roots.contains(&root) {
            roots.push(root);
        }
    }
    let mut queue: std::collections::VecDeque<(PathBuf, usize)> = std::collections::VecDeque::new();
    let mut queued: HashSet<String> = HashSet::new();
    for r in &roots {
        let k = r.to_string_lossy().to_lowercase();
        if queued.insert(k) {
            queue.push_back((r.clone(), 0));
        }
    }
    let mut visited = 0usize;
    let budget = if roots.len() > 14 { 9000usize } else { 6000usize };
    while let Some((dir, lvl)) = queue.pop_front() {
        if lvl > 5 || visited > budget {
            continue;
        }
        let rd = match fs::read_dir(&dir) {
            Ok(r) => r,
            Err(_) => continue,
        };
        let mut kids: Vec<fs::DirEntry> = rd.flatten().collect();
        kids.sort_by_key(|e| hint_rank(&leaf(&e.path())));
        for e in kids {
            let p = e.path();
            let is_dir = e.file_type().map(|ft| ft.is_dir()).unwrap_or(false);
            if !is_dir || is_reparse(&e) {
                continue;
            }
            visited += 1;
            if visited > budget {
                break;
            }
            let l = leaf(&p).to_lowercase();
            if SKIP_DIRS.contains(&l.as_str()) || is_launcher_folder(&p) {
                continue;
            }
            let key = p.to_string_lossy().to_lowercase();
            if !queued.insert(key) {
                continue;
            }
            if p.join("game_scarlett_master.exe").exists() {
                return p.to_string_lossy().to_string();
            }
            queue.push_back((p, lvl + 1));
        }
    }
    String::new()
}
pub fn profile_dir(runtime: &str) -> Option<PathBuf> {
    let data = Path::new(runtime).join("data");
    let rd = fs::read_dir(&data).ok()?;
    for e in rd.flatten() {
        if e.path().is_dir() {
            return Some(e.path());
        }
    }
    None
}

pub fn settings_ini(runtime: &str) -> Option<PathBuf> {
    profile_dir(runtime).map(|d| d.join("settings.ini")).filter(|p| p.exists())
}

const EXTRA_KEYS: &[(&str, &str)] = &[
    ("upscaler_sharpening", "sharpening"),
    ("first_person", "first_person"),
    ("graphics_quality_preset", "gfx_preset"),
    ("directional_shadow_quality", "dir_shadow"),
    ("global_illumination_quality", "gi"),
    ("lighting_quality", "lighting"),
    ("local_shadow_quality", "local_shadow"),
    ("mirror_quality", "mirror"),
    ("particle_quality", "particle"),
    ("reflection_quality", "reflection"),
    ("texture_quality", "texture_q"),
    ("volumetrics_quality", "volumetrics"),
    ("water_quality", "water"),
    ("bvh_quality", "bvh"),
    ("hair_gpu_memory_budget", "hair"),
    ("vehicle_lod_bias", "lod_bias"),
    ("vehicle_hd_count", "hd_count"),
];

pub fn read_profile_value(state: &AppState, runtime: &str) -> Value {
    let mut p = json!({
        "profile": state.profile_choice(),
        "fps": "60", "budget": 4200,
        "upscaler": "dlss", "mode": "quality", "fg": "2x", "gen": "dlss",
        "reflex": "boost", "tex": "full", "res": "default"
    });
    let opts = Path::new(runtime).join("options.ini");
    if let Some(v) = util::read_ini(&opts, "frame_rate") {
        if ["30", "40", "60"].contains(&v.as_str()) {
            p["fps"] = json!(v);
        }
    }
    if let Some(v) = util::read_ini(&opts, "stream_budget") {
        if let Ok(n) = v.parse::<i64>() {
            p["budget"] = json!(n);
        }
    }
    let mut extra = serde_json::Map::new();
    if let Some(si) = settings_ini(runtime) {
        for (ik, f) in EXTRA_KEYS {
            if let Some(v) = util::read_ini(&si, ik) {
                if !v.is_empty() && v != "default" {
                    extra.insert((*f).to_string(), json!(v));
                }
            }
        }
        for (ini_key, field) in [
            ("upscaler", "upscaler"),
            ("upscaler_mode", "mode"),
            ("frame_generation", "fg"),
            ("frame_generator", "gen"),
            ("reflex", "reflex"),
            ("texture_detail", "tex"),
            ("resolution", "res"),
        ] {
            if let Some(v) = util::read_ini(&si, ini_key) {
                if !v.is_empty() && v != "default" {
                    p[field] = json!(v);
                }
            }
        }
    }
    p["extra"] = Value::Object(extra);
    p
}

pub fn write_profile_impl(state: &AppState, runtime: &str, v: &Value) -> Value {
    let fps = v["fps"].as_str().unwrap_or("60");
    let budget = v["budget"].as_i64().unwrap_or(4200);
    let profile = v["profile"].as_str().unwrap_or("s");
    if let Ok(mut c) = state.cfg.lock() {
        c.profile = profile.to_string();
    }
    state.save_cfg();
    let opts = Path::new(runtime).join("options.ini");
    util::set_ini(&opts, "frame_rate", fps);
    util::set_ini(&opts, "stream_budget", &budget.to_string());
    let mut extra = serde_json::Map::new();
    if let Some(si) = settings_ini(runtime) {
        for (ik, f) in EXTRA_KEYS {
            if let Some(v) = util::read_ini(&si, ik) {
                if !v.is_empty() && v != "default" {
                    extra.insert((*f).to_string(), json!(v));
                }
            }
        }
        for (ini_key, field) in [
            ("upscaler", "upscaler"),
            ("upscaler_mode", "mode"),
            ("frame_generation", "fg"),
            ("frame_generator", "gen"),
            ("reflex", "reflex"),
            ("texture_detail", "tex"),
        ] {
            if let Some(val) = v[field].as_str() {
                if !val.is_empty() {
                    util::set_ini(&si, ini_key, val);
                }
            }
        }
        if let Some(res) = v["res"].as_str() {
            if !res.is_empty() && res != "default" {
                util::set_ini(&si, "resolution", res);
            }
        }
        if let Some(extra) = v["extra"].as_object() {
            for (ik, f) in EXTRA_KEYS {
                if let Some(val) = extra.get(*f).and_then(|x| x.as_str()) {
                    if !val.is_empty() && val != "default" {
                        util::set_ini(&si, ik, val);
                    }
                }
            }
        }
    }
    json!({ "ok": true, "profile": profile, "fps": fps, "budget": budget })
}

pub fn broken_dirs(runtime: &str) -> Vec<(String, String)> {
    let mut out = Vec::new();
    for sub in ["cache", "data"] {
        let p = Path::new(runtime).join(sub);
        let md = match fs::symlink_metadata(&p) {
            Ok(m) => m,
            Err(_) => continue,
        };
        if md.file_type().is_symlink() {
            match fs::read_link(&p) {
                Ok(t) => {
                    if !t.exists() {
                        out.push((sub.to_string(), t.to_string_lossy().to_string()));
                    }
                }
                Err(_) => out.push((sub.to_string(), String::new())),
            }
        }
    }
    out
}

pub fn repair_dirs(runtime: &str, base: &Path) -> Vec<String> {
    let mut fixed = Vec::new();
    let broken = broken_dirs(runtime);
    if broken.is_empty() {
        return fixed;
    }
    let mut donor: Option<PathBuf> = None;
    for (rp, _, _) in scan_runners(base, false) {
        if rp.eq_ignore_ascii_case(runtime) {
            continue;
        }
        if Path::new(&rp).join("cache").join("images").is_dir() {
            donor = Some(Path::new(&rp).join("cache"));
            break;
        }
    }
    for (sub, _) in broken {
        let p = Path::new(runtime).join(&sub);
        let _ = util::run("cmd.exe", &["/C", "rmdir", p.to_string_lossy().as_ref()]);
        let mut made = false;
        if sub == "cache" {
            if let Some(d) = &donor {
                let out = util::run(
                    "cmd.exe",
                    &["/C", "mklink", "/J", p.to_string_lossy().as_ref(), d.to_string_lossy().as_ref()],
                );
                if out.map(|o| o.status.success()).unwrap_or(false) {
                    fixed.push(format!("cache -> {}", d.display()));
                    made = true;
                }
            }
        }
        if !made {
            if fs::create_dir_all(&p).is_ok() {
                fixed.push(format!("{} ok", sub));
            }
        }
    }
    fixed
}

fn sync_vodka_config(runtime: &str, game_dir: &str) -> bool {
    let appdata = std::env::var("APPDATA").unwrap_or_default();
    let cfg = Path::new(&appdata).join("app.skuza.vodka").join("launcher-config.json");
    if !cfg.exists() {
        return false;
    }
    if let Ok(txt) = fs::read_to_string(&cfg) {
        if let Ok(mut j) = serde_json::from_str::<Value>(&txt) {
            let mut changed = false;
            if let Some(paths) = j.get_mut("paths") {
                let want_exe = Path::new(runtime).join("vodka.exe").to_string_lossy().to_string();
                if paths["larpExe"].as_str() != Some(want_exe.as_str()) {
                    paths["larpExe"] = json!(want_exe);
                    changed = true;
                }
                if !game_dir.is_empty() && Path::new(game_dir).is_dir() && paths["gameDir"].as_str() != Some(game_dir) {
                    paths["gameDir"] = json!(game_dir);
                    changed = true;
                }
            }
            if changed {
                if let Ok(out) = serde_json::to_string_pretty(&j) {
                    let _ = fs::write(&cfg, out);
                }
            }
            return changed;
        }
    }
    false
}

fn apply_runtime_env(cmd: &mut Command, runtime: &str, fps: &str) {
    let rt = Path::new(runtime);
    cmd.env("LARP_CACHE_DIR", rt.join("cache"));
    cmd.env("LARP_DATA_DIR", rt.join("data"));
    cmd.env("LARP_FRAME_RATE", fps);
    if rt.join("vodka.exe").exists() {
        cmd.env("LARP_DLSS_PATH", rt.join("dlss"));
        cmd.env("LARP_FSR_PATH", rt.join("fsr"));
        if rt.join("streamline").exists() {
            cmd.env("LARP_STREAMLINE_DIR", rt.join("streamline"));
        }
        if rt.join("mfg").join("MFGUnlocker.dll").exists() {
            cmd.env("LARP_MFG_UNLOCKER", rt.join("mfg").join("MFGUnlocker.dll"));
        }
        let appdata = std::env::var("APPDATA").unwrap_or_default();
        let cfgp = Path::new(&appdata).join("app.skuza.vodka").join("launcher-config.json");
        if let Ok(t) = fs::read_to_string(cfgp) {
            if let Ok(j) = serde_json::from_str::<Value>(&t) {
                if let Some(d) = j["paths"]["dataDir"].as_str() {
                    if !d.is_empty() {
                        cmd.env("LARP_DATA_DIR", d);
                    }
                }
                if let Some(d) = j["paths"]["cacheDir"].as_str() {
                    if !d.is_empty() {
                        cmd.env("LARP_CACHE_DIR", d);
                    }
                }
            }
        }
    } else {
        cmd.env("LARP_DLSS_PATH", rt.join("bin").join("dlss"));
        cmd.env("LARP_FSR_PATH", rt.join("bin").join("fsr"));
    }
}

pub fn play_log_path(runtime: &str) -> String {
    let rt = Path::new(runtime);
    if rt.join("vodka.exe").exists() {
        let mut best: Option<(std::time::SystemTime, PathBuf)> = None;
        for dir in [rt.to_path_buf(), rt.join("logs")] {
            if let Ok(rd) = fs::read_dir(&dir) {
                for e in rd.flatten() {
                    let n = e.file_name().to_string_lossy().to_string();
                    if n.starts_with("RTXMFG-vodka-") && n.ends_with(".log") {
                        if let Ok(md) = e.metadata() {
                            if let Ok(t) = md.modified() {
                                if best.as_ref().map(|(bt, _)| t > *bt).unwrap_or(true) {
                                    best = Some((t, e.path()));
                                }
                            }
                        }
                    }
                }
            }
        }
        if let Some((_, p)) = best {
            return p.to_string_lossy().to_string();
        }
    }
    rt.join("logs").join("play.log").to_string_lossy().to_string()
}

pub fn read_play_log(runtime: &str) -> String {
    let p = play_log_path(runtime);
    let t = util::read_text(Path::new(&p));
    let tail = util::tail_lines(&t, 220);
    if tail.len() > 32000 { tail[tail.len() - 32000..].to_string() } else { tail }
}

fn find_last_error(runtime: &str) -> Option<String> {
    let p = play_log_path(runtime);
    let t = util::read_text(Path::new(&p));
    for line in t.lines().rev().take(200) {
        let l = line.trim();
        if l.starts_with("Error") || l.starts_with("Caused by") {
            return Some(l.to_string());
        }
    }
    None
}

fn set_priority(pid: u32) {
    use windows::Win32::Foundation::CloseHandle;
    use windows::Win32::System::Threading::{
        OpenProcess, SetPriorityClass, HIGH_PRIORITY_CLASS, PROCESS_SET_INFORMATION,
    };
    unsafe {
        if let Ok(h) = OpenProcess(PROCESS_SET_INFORMATION, false, pid) {
            let _ = SetPriorityClass(h, HIGH_PRIORITY_CLASS);
            let _ = CloseHandle(h);
        }
    }
}

pub fn set_game_priority() {
    let out = util::run_text("tasklist", &["/FO", "CSV", "/NH"]);
    for line in out.lines() {
        let f: Vec<&str> = line.split("\",\"").collect();
        if f.len() < 2 {
            continue;
        }
        let name = f[0].trim_matches('"').to_lowercase();
        if name == "game_scarlett_master.exe" || name == "larp.exe" {
            if let Ok(pid) = f[1].trim_matches('"').parse::<u32>() {
                set_priority(pid);
            }
        }
    }
}

fn launch_impl(state: &AppState, runtime: &str, game_dir: &str, turbo: bool) -> Result<Value, String> {
    if runtime.is_empty() {
        return Ok(json!({ "ok": false, "error": "no_runtime" }));
    }
    {
        let mut ch = state.child.lock().map_err(|e| e.to_string())?;
        if let Some(c) = ch.as_mut() {
            match c.try_wait() {
                Ok(None) => return Ok(json!({ "ok": false, "error": "already_running" })),
                _ => {
                    *ch = None;
                }
            }
        }
    }
    let kind = kind_of(runtime);
    if kind == "none" {
        return Ok(json!({ "ok": false, "error": "not_runner" }));
    }
    let prof = read_profile_value(state, runtime);
    let fps = prof["fps"].as_str().unwrap_or("60").to_string();
    let budget = prof["budget"].as_i64().unwrap_or(4200);
    let series_s = prof["profile"].as_str().unwrap_or("s") == "s";
    let rt = Path::new(runtime);
    let mut gd = game_dir.trim().to_string();
    if gd.is_empty() {
        gd = state.game_dir();
    }
    if gd.is_empty() || !Path::new(&gd).join("game_scarlett_master.exe").exists() {
        gd = find_game_dir_impl(state);
        if !gd.is_empty() {
            state.set_game_dir(&gd);
        }
    }
    if kind == "vodka" {
        let exe = if rt.join("vodka-launcher.exe").exists() {
            rt.join("vodka-launcher.exe")
        } else {
            rt.join("vodka.exe")
        };
        sync_vodka_config(runtime, &gd);
        let child = Command::new(&exe)
            .current_dir(rt)
            .creation_flags(util::CREATE_NO_WINDOW)
            .stdin(Stdio::null())
            .spawn()
            .map_err(|e| format!("spawn: {}", e))?;
        let pid = child.id();
        *state.child.lock().map_err(|e| e.to_string())? = Some(child);
        if let Ok(mut c) = state.cfg.lock() {
            c.launches += 1;
            c.sessions += 1;
        }
        state.save_cfg();
        state.add_log(&format!("launch vodka pid={}", pid));
        return Ok(json!({ "ok": true, "kind": "vodka", "pid": pid }));
    }
    if gd.is_empty() {
        return Ok(json!({ "ok": false, "error": "no_game" }));
    }
    let _ = repair_dirs(runtime, state.base.as_path());
    if !broken_dirs(runtime).is_empty() {
        return Ok(json!({ "ok": false, "error": "broken_dirs" }));
    }
    let title = Path::new(&gd).join("game_scarlett_master.exe");
    if kind == "larp" {
        let lp = rt.join("bin").join("launch.ps1");
        let opt = rt.join("options.ini");
        if opt.exists() {
            util::set_ini(&opt, "frame_rate", &fps);
            util::set_ini(&opt, "stream_budget", &budget.to_string());
        }
        let mut args: Vec<String> = vec![
            "-NoProfile".into(),
            "-ExecutionPolicy".into(),
            "Bypass".into(),
            "-File".into(),
            lp.to_string_lossy().to_string(),
        ];
        if series_s {
            args.push("-SeriesS".into());
        }
        let child = CommandExtWrap::spawn_hidden("powershell.exe", &args, Some(rt))
            .map_err(|e| format!("spawn: {}", e))?;
        let pid = child.id();
        *state.child.lock().map_err(|e| e.to_string())? = Some(child);
        if let Ok(mut c) = state.cfg.lock() {
            c.launches += 1;
            c.sessions += 1;
        }
        state.save_cfg();
        state.add_log(&format!("launch larp pid={} series_{}", pid, if series_s { "s" } else { "x" }));
        if turbo {
            set_game_priority();
        }
        return Ok(json!({ "ok": true, "kind": "larp", "pid": pid }));
    }
    let exe = rt.join("bin").join("larp.exe");
    if !exe.exists() {
        return Ok(json!({ "ok": false, "error": "no_exe" }));
    }
    let logs = rt.join("logs");
    let _ = fs::create_dir_all(&logs);
    let out_f = fs::File::create(logs.join("play.log")).ok();
    let err_f = fs::File::create(logs.join("play.log.err")).ok();
    let mut cmd = Command::new(&exe);
    apply_runtime_env(&mut cmd, runtime, &fps);
    cmd.current_dir(rt).creation_flags(util::CREATE_NO_WINDOW);
    cmd.arg("run").arg(&title).arg("--execute");
    if series_s {
        cmd.arg("--console").arg("series-s");
    }
    cmd.arg("--stream-budget").arg(budget.to_string());
    cmd.arg("--").arg("-skipToIIS");
    if let Some(f) = out_f {
        cmd.stdout(Stdio::from(f));
    }
    if let Some(f) = err_f {
        cmd.stderr(Stdio::from(f));
    }
    cmd.stdin(Stdio::null());
    let child = cmd.spawn().map_err(|e| format!("spawn: {}", e))?;
    let pid = child.id();
    *state.child.lock().map_err(|e| e.to_string())? = Some(child);
    if let Ok(mut c) = state.cfg.lock() {
        c.launches += 1;
        c.sessions += 1;
    }
    state.save_cfg();
    state.add_log(&format!("launch direct pid={}", pid));
    if turbo {
        set_game_priority();
    }
    Ok(json!({ "ok": true, "kind": "direct", "pid": pid }))
}

// helper for hidden spawn with cwd
struct CommandExtWrap;
impl CommandExtWrap {
    fn spawn_hidden(program: &str, args: &[String], cwd: Option<&Path>) -> std::io::Result<std::process::Child> {
        let mut c = Command::new(program);
        c.args(args)
            .creation_flags(util::CREATE_NO_WINDOW)
            .stdin(Stdio::null());
        if let Some(d) = cwd {
            c.current_dir(d);
        }
        c.spawn()
    }
}

fn game_status_impl(state: &AppState, runtime: &str) -> Value {
    let mut ch = match state.child.lock() {
        Ok(g) => g,
        Err(e) => return json!({ "running": false, "error": e.to_string() }),
    };
    if let Some(c) = ch.as_mut() {
        match c.try_wait() {
            Ok(None) => return json!({ "running": true, "pid": c.id() }),
            Ok(Some(st)) => {
                *ch = None;
                let err = find_last_error(runtime);
                return json!({ "running": false, "code": st.code(), "error_line": err });
            }
            Err(_) => {
                *ch = None;
            }
        }
    }
    json!({ "running": false })
}

fn stop_impl(state: &AppState) -> Value {
    let mut ch = match state.child.lock() {
        Ok(g) => g,
        Err(e) => return json!({ "ok": false, "error": e.to_string() }),
    };
    if let Some(mut c) = ch.take() {
        let pid = c.id();
        let pid_s = pid.to_string();
        let _ = util::run("taskkill.exe", &["/PID", &pid_s, "/T", "/F"]);
        let _ = c.kill();
        for n in ["game_scarlett_master.exe"] {
            let _ = util::run("taskkill.exe", &["/IM", n, "/F"]);
        }
        return json!({ "ok": true, "pid": pid });
    }
    let _ = util::run("taskkill.exe", &["/IM", "game_scarlett_master.exe", "/F"]);
    json!({ "ok": true })
}

fn warm_impl(state: &AppState, runtime: &str, game_dir: &str) -> Value {
    let rt = Path::new(runtime);
    let mut gd = game_dir.to_string();
    if gd.is_empty() {
        gd = find_game_dir_impl(state);
    }
    let title = Path::new(&gd).join("game_scarlett_master.exe");
    if gd.is_empty() || !title.exists() {
        return json!({ "ok": false, "error": "no_game" });
    }
    if let Ok(mut ch) = state.child.lock() {
        if let Some(c) = ch.as_mut() {
            if matches!(c.try_wait(), Ok(None)) {
                return json!({ "ok": false, "error": "running" });
            }
            *ch = None;
        }
    }
    let exe = if rt.join("vodka.exe").exists() { rt.join("vodka.exe") } else { rt.join("bin").join("larp.exe") };
    if !exe.exists() {
        return json!({ "ok": false, "error": "no_exe" });
    }
    let prof = read_profile_value(state, runtime);
    let fps = prof["fps"].as_str().unwrap_or("60").to_string();
    let budget = prof["budget"].as_i64().unwrap_or(4200);
    let series_s = prof["profile"].as_str().unwrap_or("s") == "s";
    let logs = rt.join("logs");
    let _ = fs::create_dir_all(&logs);
    let mut cmd = Command::new(&exe);
    apply_runtime_env(&mut cmd, runtime, &fps);
    cmd.env("LARP_PRELOAD", "1");
    cmd.current_dir(rt).creation_flags(util::CREATE_NO_WINDOW).stdin(Stdio::null());
    cmd.arg("run").arg(&title).arg("--execute");
    if series_s {
        cmd.arg("--console").arg("series-s");
    }
    cmd.arg("--stream-budget").arg(budget.to_string());
    if let Some(f) = fs::File::create(logs.join("play.log")).ok() {
        cmd.stdout(Stdio::from(f));
    }
    if let Some(f) = fs::File::create(logs.join("play.log.err")).ok() {
        cmd.stderr(Stdio::from(f));
    }
    match cmd.spawn() {
        Ok(c) => {
            let pid = c.id();
            if let Ok(mut ch) = state.child.lock() {
                *ch = Some(c);
            }
            json!({ "ok": true, "pid": pid })
        }
        Err(e) => json!({ "ok": false, "error": e.to_string() }),
    }
}

// ---------- Tauri commands ----------

#[tauri::command]
pub async fn scan_runners_cmd(state: tauri::State<'_, AppState>, deep: bool) -> Result<Value, String> {
    let st = state.inner().clone();
    tauri::async_runtime::spawn_blocking(move || {
        let list: Vec<Value> = scan_runners(st.base.as_path(), deep)
            .into_iter()
            .map(|(path, name, kind)| json!({ "path": path, "name": name, "kind": kind }))
            .collect();
        let rt = st.runtime();
        let rt_kind = kind_of(&rt).to_string();
        json!({ "runners": list, "runtime": rt, "runtime_kind": rt_kind })
    })
    .await
    .map_err(|e| e.to_string())
}

#[tauri::command]
pub async fn find_game_dir_cmd(state: tauri::State<'_, AppState>) -> Result<Value, String> {
    let st = state.inner().clone();
    tauri::async_runtime::spawn_blocking(move || {
        let gd = find_game_dir_impl(&st);
        if !gd.is_empty() {
            st.set_game_dir(&gd);
        }
        json!({ "game_dir": gd })
    })
    .await
    .map_err(|e| e.to_string())
}

#[tauri::command]
pub fn get_profile(state: tauri::State<'_, AppState>) -> Value {
    read_profile_value(&state, &state.runtime())
}

#[tauri::command]
pub fn save_profile(state: tauri::State<'_, AppState>, profile: Value) -> Value {
    let rt = state.runtime();
    if rt.is_empty() {
        return json!({ "ok": false, "error": "no_runtime" });
    }
    write_profile_impl(&state, &rt, &profile)
}

#[tauri::command]
pub async fn launch_game_cmd(
    state: tauri::State<'_, AppState>,
    game_dir: String,
    turbo: bool,
) -> Result<Value, String> {
    let st = state.inner().clone();
    tauri::async_runtime::spawn_blocking(move || {
        let rt = st.runtime();
        launch_impl(&st, &rt, &game_dir, turbo)
    })
    .await
    .map_err(|e| e.to_string())?
}

#[tauri::command]
pub fn game_status(state: tauri::State<'_, AppState>) -> Value {
    let rt = state.runtime();
    game_status_impl(&state, &rt)
}

#[tauri::command]
pub fn stop_game(state: tauri::State<'_, AppState>) -> Value {
    stop_impl(&state)
}

#[tauri::command]
pub fn read_play_log_cmd(state: tauri::State<'_, AppState>) -> Value {
    let rt = state.runtime();
    json!({ "text": read_play_log(&rt), "path": play_log_path(&rt) })
}

#[tauri::command]
pub async fn warm_shaders_cmd(state: tauri::State<'_, AppState>, game_dir: String) -> Result<Value, String> {
    let st = state.inner().clone();
    tauri::async_runtime::spawn_blocking(move || {
        let rt = st.runtime();
        warm_impl(&st, &rt, &game_dir)
    })
    .await
    .map_err(|e| e.to_string())
}

#[tauri::command]
pub fn add_runner_folder(state: tauri::State<'_, AppState>, folder: String) -> Value {
    let p = Path::new(&folder);
    if !p.is_dir() {
        return json!({ "ok": false, "error": "not_dir" });
    }
    let kind = kind_of(&folder);
    if kind != "none" {
        state.set_runtime(&folder);
        return json!({ "ok": true, "kind": "runtime", "path": folder, "name": leaf(p), "runner_kind": kind });
    }
    if p.join("game_scarlett_master.exe").exists() {
        state.set_game_dir(&folder);
        return json!({ "ok": true, "kind": "game", "path": folder });
    }
    // maybe parent Game? or inside folder is Game/game_scarlett_master.exe
    if let Ok(rd) = fs::read_dir(p) {
        for e in rd.flatten() {
            let q = e.path();
            if q.is_dir() && q.join("game_scarlett_master.exe").exists() {
                let s = q.to_string_lossy().to_string();
                state.set_game_dir(&s);
                return json!({ "ok": true, "kind": "game", "path": s });
            }
        }
    }
    json!({ "ok": false, "error": "not_runner_or_game" })
}

#[tauri::command]
pub fn set_runtime_cmd(state: tauri::State<'_, AppState>, path: String) -> Value {
    let kind = kind_of(&path);
    if kind == "none" {
        return json!({ "ok": false, "error": "not_runner" });
    }
    state.set_runtime(&path);
    json!({ "ok": true, "kind": kind, "profile": read_profile_value(&state, &path) })
}

#[allow(dead_code)]
pub fn profile_for_ui(state: &AppState) -> Value {
    read_profile_value(state, &state.runtime())
}
