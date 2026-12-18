use serde::{Deserialize, Serialize};
use std::fs;
use std::path::PathBuf;
use std::process::Child;
use std::sync::{Arc, Mutex};

pub const APP_VERSION: &str = "4.1.1";
pub const REPO: &str = "sunsetcomp/LarpX";
pub const FLUXER_DEFAULT: &str = "https://fluxer.gg/lwgea7Sl";
pub const DLSS5_URL: &str = "https://www.nvidia.com/en-us/geforce/technologies/dlss";

#[derive(Clone, Serialize, Deserialize, Debug)]
#[serde(default)]
pub struct UiConfig {
    pub lang: String,
    pub lang_migrated: bool,
    pub theme: String,
    pub sound: bool,
    pub video: bool,
    pub notify: bool,
    pub owner: bool,
    pub runtime: String,
    pub launches: i64,
    pub sessions: i64,
    pub profile: String,
    pub fluxer: String,
    pub overlay: bool,
    pub overlay_autostart: bool,
    pub launch_priority: bool,
    pub ai_provider: String,
    pub telemetry: bool,
    pub skin: String,
}
impl Default for UiConfig {
    fn default() -> Self {
        Self {
            lang: "en".into(),
            lang_migrated: false,
            theme: "vice".into(),
            sound: true,
            video: true,
            notify: true,
            owner: false,
            runtime: String::new(),
            launches: 0,
            sessions: 0,
            profile: "s".into(),
            fluxer: FLUXER_DEFAULT.into(),
            overlay: false,
            overlay_autostart: true,
            launch_priority: false,
            ai_provider: "auto".into(),
            telemetry: true,
            skin: "larpx".into(),
        }
    }
}

#[derive(Clone)]
pub struct AppState {
    pub base: Arc<PathBuf>,
    pub data: Arc<PathBuf>,
    pub cfg: Arc<Mutex<UiConfig>>,
    pub child: Arc<Mutex<Option<Child>>>,
    #[allow(dead_code)]
    pub log: Arc<Mutex<Vec<String>>>,
}

impl AppState {
    pub fn new() -> Self {
        let base = std::env::var("LARPX_BASE_DIR")
            .ok()
            .map(PathBuf::from)
            .unwrap_or_else(|| {
                std::env::current_exe()
                    .ok()
                    .and_then(|p| p.parent().map(|p| p.to_path_buf()))
                    .unwrap_or_else(|| PathBuf::from("."))
            });
        let data = if base.join("data").is_dir() {
            base.join("data")
        } else {
            base.clone()
        };
        let mut cfg = fs::read_to_string(data.join("ui.json"))
            .ok()
            .and_then(|s| serde_json::from_str::<UiConfig>(s.trim_start_matches('\u{feff}')).ok())
            .unwrap_or_default();
        if !["ru", "en", "de", "es"].contains(&cfg.lang.as_str()) {
            cfg.lang = "en".into();
        }
        if !cfg.lang_migrated {
            cfg.lang = "en".into();
            cfg.lang_migrated = true;
        }
        if !["vice", "violet", "ice"].contains(&cfg.theme.as_str()) {
            cfg.theme = "vice".into();
        }
        if !["s", "x"].contains(&cfg.profile.as_str()) {
            cfg.profile = "s".into();
        }
        if !["larpx", "vodka", "americas"].contains(&cfg.skin.as_str()) {
            cfg.skin = "larpx".into();
        }
        let st = Self {
            base: Arc::new(base),
            data: Arc::new(data),
            cfg: Arc::new(Mutex::new(cfg)),
            child: Arc::new(Mutex::new(None)),
            log: Arc::new(Mutex::new(Vec::new())),
        };
        st.save_cfg();
        st
    }

    pub fn save_cfg(&self) {
        if let Ok(c) = self.cfg.lock() {
            if let Ok(js) = serde_json::to_string_pretty(&*c) {
                let _ = fs::create_dir_all(self.data.as_path());
                let _ = fs::write(self.data.join("ui.json"), js);
            }
        }
    }

    pub fn add_log(&self, line: &str) {
        let dir = self.data.join("logs");
        let _ = fs::create_dir_all(&dir);
        use std::io::Write;
        if let Ok(mut f) = fs::OpenOptions::new().create(true).append(true).open(dir.join("app.log")) {
            let _ = writeln!(f, "{}", line);
        }
    }

    pub fn runtime(&self) -> String {
        self.cfg.lock().map(|c| c.runtime.clone()).unwrap_or_default()
    }

    pub fn set_runtime(&self, rt: &str) {
        if let Ok(mut c) = self.cfg.lock() {
            c.runtime = rt.to_string();
        }
        self.save_cfg();
    }

    pub fn lang(&self) -> String {
        self.cfg.lock().map(|c| c.lang.clone()).unwrap_or_else(|_| "en".into())
    }

    pub fn profile_choice(&self) -> String {
        self.cfg.lock().map(|c| c.profile.clone()).unwrap_or_else(|_| "s".into())
    }

    pub fn game_dir(&self) -> String {
        crate::util::read_text(&self.data.join("game-dir.txt")).trim().to_string()
    }

    pub fn set_game_dir(&self, dir: &str) {
        let _ = fs::write(self.data.join("game-dir.txt"), dir);
    }

    pub fn backup_dir(&self) -> PathBuf {
        let d = self.data.join("backup");
        let _ = fs::create_dir_all(&d);
        d
    }
    pub fn setups_dir(&self) -> PathBuf {
        let d = self.data.join("setups");
        let _ = fs::create_dir_all(&d);
        d
    }
    pub fn reports_dir(&self) -> PathBuf {
        let d = self.data.join("reports");
        let _ = fs::create_dir_all(&d);
        d
    }
    pub fn logs_dir(&self) -> PathBuf {
        let d = self.data.join("logs");
        let _ = fs::create_dir_all(&d);
        d
    }
}
