#![cfg_attr(not(debug_assertions), windows_subsystem = "windows")]

mod ai_secret;
mod community;
mod hybrid;
mod launch;
mod maint;
mod mqtt;
mod net;
mod state;
mod sys;
mod telemetry;
mod tweaks;
mod update;
mod users;
mod util;

use crate::state::{AppState, APP_VERSION, DLSS5_URL};
use serde_json::{json, Value};
use tauri::{Manager, WebviewUrl, WebviewWindowBuilder};

#[tauri::command]
fn ui_ready(app: tauri::AppHandle) {
    if let Some(w) = app.get_webview_window("main") {
        let _ = w.show();
        let _ = w.set_focus();
    }
}

#[tauri::command]
fn overlay_toggle(app: tauri::AppHandle, state: tauri::State<'_, AppState>, show: bool) -> Value {
    if let Some(w) = app.get_webview_window("overlay") {
        if show {
            let _ = w.set_ignore_cursor_events(true);
            if let Ok(Some(m)) = w.primary_monitor() {
                let size = m.size();
                let scale = m.scale_factor();
                let x = size.width as i32 - (450.0 * scale) as i32;
                let y = (24.0 * scale) as i32;
                let _ = w.set_position(tauri::PhysicalPosition::new(x.max(0), y.max(0)));
            }
            let _ = w.show();
        } else {
            let _ = w.hide();
        }
    }
    if let Ok(mut c) = state.cfg.lock() {
        c.overlay = show;
    }
    state.save_cfg();
    json!({ "ok": true, "visible": show })
}

#[tauri::command]
async fn chat_send(messages: Vec<Value>, model: String) -> Result<Value, String> {
    tauri::async_runtime::spawn_blocking(move || {
        let ua = format!("LarpXNext/{}", APP_VERSION);
        let client = net::client(75, Some(&ua));
        let mut models: Vec<String> = Vec::new();
        let req_model = model.trim().to_string();
        if !req_model.is_empty() {
            models.push(req_model);
        }
        for m in ["openai", "openai-fast"] {
            if !models.iter().any(|x| x == m) {
                models.push(m.to_string());
            }
        }
        let mut last_err = String::new();
        for m in models {
            let body = serde_json::json!({
                "model": m,
                "messages": messages,
                "temperature": 0.45,
                "max_tokens": 900,
                "referrer": "larpx-next"
            });
            match client
                .post("https://text.pollinations.ai/openai")
                .header(reqwest::header::CONTENT_TYPE, "application/json")
                .header(reqwest::header::REFERER, "https://github.com/sunsetcomp/LarpX")
                .body(serde_json::to_string(&body).unwrap_or_default())
                .send()
            {
                Ok(r) => {
                    let status = r.status().as_u16();
                    if status == 402 {
                        let retry = r
                            .headers()
                            .get("retry-after")
                            .and_then(|v| v.to_str().ok())
                            .and_then(|s| s.trim().parse::<u64>().ok())
                            .unwrap_or(45)
                            .clamp(1, 120);
                        return serde_json::json!({ "ok": false, "rate": true, "retry_after": retry, "error": "FREE_LIMIT" });
                    }
                    if r.status().is_success() {
                        let txt = r.text().unwrap_or_default();
                        let v: Value = match serde_json::from_str(&txt) {
                            Ok(v) => v,
                            Err(e) => { last_err = e.to_string(); continue; }
                        };
                        let content = v["choices"][0]["message"]["content"].as_str().unwrap_or("").trim().to_string();
                        if !content.is_empty() {
                            let used = v["model"].as_str().unwrap_or(&m).to_string();
                            return serde_json::json!({ "ok": true, "reply": content, "model": used });
                        }
                        last_err = "empty reply".to_string();
                    } else {
                        let txt = r.text().unwrap_or_default();
                        let short: String = txt.chars().take(160).collect();
                        last_err = format!("HTTP {} {}", status, short);
                    }
                }
                Err(e) => { last_err = e.to_string(); }
            }
        }
        serde_json::json!({ "ok": false, "error": last_err })
    })
    .await
    .map_err(|e| e.to_string())
}

static FEEDBACK_KEY: &str = "larpx_next_fb_7f3a9c2e_2026";

#[tauri::command]
fn owner_code() -> String {
    ai_secret::owner_code()
}

#[tauri::command]
fn is_owner_pc() -> bool {
    let want = ai_secret::owner_pc_hash();
    if want == 0 { return false; }
    let user = std::env::var("USERNAME").unwrap_or_default().to_lowercase();
    let mut h: u64 = 0xcbf29ce484222325;
    for b in user.as_bytes() { h ^= *b as u64; h = h.wrapping_mul(0x100000001b3); }
    h == want
}

#[tauri::command]
async fn feedback_send(state: tauri::State<'_, AppState>, rating: u32, comment: String, question: String, answer: String, provider: String) -> Result<Value, String> {
    let st = state.inner().clone();
    tauri::async_runtime::spawn_blocking(move || {
        let cut = |s: &str, n: usize| -> String { s.chars().filter(|c| *c != '\n' && *c != '\r').take(n).collect::<String>() };
        let ts = std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH).map(|d| d.as_secs()).unwrap_or(0);
        let line = format!("{} | v{} | {} | {}/10 | {} | Q: {} | A: {}", ts, APP_VERSION, provider, rating.min(10), cut(&comment, 200), cut(&question, 160), cut(&answer, 160));
        let _ = std::fs::create_dir_all(st.data.as_path());
        if let Ok(mut f) = std::fs::OpenOptions::new().create(true).append(true).open(st.data.join("feedback.txt")) {
            use std::io::Write;
            let _ = writeln!(f, "{}", line);
        }
        let fb_ua = format!("LarpXNext/{}", APP_VERSION);
        let client = net::client(20, Some(&fb_ua));
        let read_url = format!("https://textdb.online/{}", FEEDBACK_KEY);
        let mut prev = String::new();
        if let Ok(r) = client.get(&read_url).send() {
            if r.status().is_success() { prev = r.text().unwrap_or_default(); }
        }
        let mut lines: Vec<String> = prev.lines().filter(|l| !l.trim().is_empty()).map(|s| s.to_string()).collect();
        lines.push(line.clone());
        if lines.len() > 250 { let n = lines.len() - 250; lines.drain(0..n); }
        let joined = lines.join("\r\n");
        let upd_url = format!("https://textdb.online/update/?key={}", FEEDBACK_KEY);
        let body = format!("value={}", net::urlenc(&joined));
        let mut remote = false;
        let mut err = String::new();
        match client.post(&upd_url).header(reqwest::header::CONTENT_TYPE, "application/x-www-form-urlencoded").body(body).send() {
            Ok(r) if r.status().is_success() => { remote = true; }
            Ok(r) => { err = format!("HTTP {}", r.status().as_u16()); }
            Err(e) => { err = e.to_string(); }
        }
        json!({ "ok": true, "remote": remote, "error": err })
    })
    .await
    .map_err(|e| e.to_string())
}

#[tauri::command]
async fn anymodel_chat(messages: Vec<Value>, model: String) -> Result<Value, String> {
    tauri::async_runtime::spawn_blocking(move || {
        let am_ua = format!("LarpXNext/{}", APP_VERSION);
        let client = net::client(100, Some(&am_ua));
        let key = ai_secret::key();
        let mut models: Vec<String> = Vec::new();
        if !model.trim().is_empty() {
            models.push(model.trim().to_string());
        } else {
            for m in ["am/laguna-xs-2.1", "am/nemotron-3.5-lightning-30b-a3b", "am/nemotron-3-nano-omni-30b-a3b-reasoning", "ag/gemini-2.5-flash-lite", "ag/gemini-3.5-flash-lite", "am/nemotron-3-ultra-550b-a55b", "cc/claude-haiku-5-5"] {
                models.push(m.to_string());
            }
        }
        let mut last_err = String::new();
        for m in models {
            let body = serde_json::json!({ "model": m, "messages": messages, "temperature": 0.45, "max_tokens": 700 });
            match client.post("https://anymodel.org/v1/chat/completions")
                .header(reqwest::header::AUTHORIZATION, format!("Bearer {}", key))
                .header(reqwest::header::CONTENT_TYPE, "application/json")
                .body(serde_json::to_string(&body).unwrap_or_default())
                .send()
            {
                Ok(r) if r.status().is_success() => {
                    let txt = r.text().unwrap_or_default();
                    let v: Value = serde_json::from_str(&txt).unwrap_or(Value::Null);
                    let reply = v["choices"][0]["message"]["content"].as_str().unwrap_or("").trim().to_string();
                    if !reply.is_empty() {
                        return serde_json::json!({ "ok": true, "reply": reply, "model": m });
                    }
                    last_err = "empty reply".to_string();
                }
                Ok(r) => { let st = r.status().as_u16(); let txt = r.text().unwrap_or_default(); last_err = format!("HTTP {} {}", st, txt.chars().take(140).collect::<String>()); }
                Err(e) => { last_err = e.to_string(); }
            }
        }
        serde_json::json!({ "ok": false, "error": last_err })
    }).await.map_err(|e| e.to_string())
}

#[tauri::command]
fn quit_app(app: tauri::AppHandle) {
    app.exit(0);
}

#[tauri::command]
async fn bootstrap(state: tauri::State<'_, AppState>) -> Result<Value, String> {
    let st = state.inner().clone();
    tauri::async_runtime::spawn_blocking(move || {
        let found = launch::scan_runners(st.base.as_path(), false);
        let mut rt = st.runtime();
        if !rt.is_empty() {
            if let Ok(c) = std::fs::canonicalize(&rt) {
                let cs = c.to_string_lossy().to_string();
                let cs = cs.strip_prefix("\\\\?\\").unwrap_or(&cs).to_string();
                if cs != rt && launch::kind_of(&cs) != "none" {
                    st.set_runtime(&cs);
                    rt = cs;
                }
            }
        }
        if rt.is_empty() || launch::kind_of(&rt) == "none" {
            let pick = found
                .iter()
                .find(|(_, n, k)| k == "larp" && n.eq_ignore_ascii_case("Larp"))
                .or_else(|| found.iter().find(|(_, _, k)| k != "none"));
            if let Some((p, _, _)) = pick {
                st.set_runtime(p);
                rt = p.clone();
            }
        }
        let runners: Vec<Value> = found
            .into_iter()
            .map(|(path, name, kind)| json!({ "path": path, "name": name, "kind": kind }))
            .collect();
        let rtk = launch::kind_of(&rt).to_string();
        let mut gd = st.game_dir();
        if gd.is_empty() || !std::path::Path::new(&gd).join("game_scarlett_master.exe").exists() {
            let found = launch::find_game_dir_impl(&st);
            if !found.is_empty() {
                st.set_game_dir(&found);
                gd = found;
            }
        }
        let profile = launch::read_profile_value(&st, &rt);
        let cfg = st.cfg.lock().map(|c| c.clone()).unwrap_or_default();
        json!({
            "version": APP_VERSION,
            "cfg": cfg,
            "runners": runners,
            "runtime": rt,
            "runtime_kind": rtk,
            "game_dir": gd,
            "profile": profile,
            "gpu": sys::gpu_info(),
            "overlays": sys::overlays_scan(),
            "dlss5": DLSS5_URL
        })
    })
    .await
    .map_err(|e| e.to_string())
}

#[tauri::command]
fn save_settings(state: tauri::State<'_, AppState>, patch: Value) -> Value {
    if let Ok(mut c) = state.cfg.lock() {
        if let Some(v) = patch["lang"].as_str() {
            if ["ru", "en", "de", "es"].contains(&v) {
                c.lang = v.to_string();
            }
        }
        if let Some(v) = patch["theme"].as_str() {
            if ["vice", "ember", "violet", "ice", "custom"].contains(&v) {
                c.theme = v.to_string();
            }
        }
        if let Some(v) = patch["sound"].as_bool() {
            c.sound = v;
        }
        if let Some(v) = patch["video"].as_bool() {
            c.video = v;
        }
        if let Some(v) = patch["notify"].as_bool() {
            c.notify = v;
        }
        if let Some(v) = patch["owner"].as_bool() {
            c.owner = v;
        }
        if let Some(v) = patch["runtime"].as_str() {
            c.runtime = v.to_string();
        }
        if let Some(v) = patch["profile"].as_str() {
            if ["s", "x"].contains(&v) {
                c.profile = v.to_string();
            }
        }
        if let Some(v) = patch["overlay"].as_bool() { c.overlay = v; }
        if let Some(v) = patch["overlay_autostart"].as_bool() { c.overlay_autostart = v; }
        if let Some(v) = patch["launch_priority"].as_bool() { c.launch_priority = v; }
        if let Some(v) = patch["telemetry"].as_bool() { c.telemetry = v; }
        if let Some(v) = patch["skin"].as_str() {
            if ["larpx", "vodka", "americas"].contains(&v) { c.skin = v.to_string(); }
        }
        if let Some(v) = patch["ai_provider"].as_str() {
            if ["auto", "pollinations", "anymodel", "am/laguna-xs-2.1", "am/nemotron-3.5-lightning-30b-a3b", "am/nemotron-3-nano-omni-30b-a3b-reasoning", "ag/gemini-2.5-flash-lite", "ag/gemini-3.5-flash-lite", "am/nemotron-3-ultra-550b-a55b", "cc/claude-haiku-5-5"].contains(&v) { c.ai_provider = v.to_string(); }
        }
    }
    state.save_cfg();
    json!({ "ok": true })
}

#[tauri::command]
fn app_log(state: tauri::State<'_, AppState>) -> Value {
    let p = state.logs_dir().join("app.log");
    let text = util::tail_lines(&util::read_text(&p), 200);
    json!({ "text": text })
}

#[tauri::command]
fn open_data_folder(state: tauri::State<'_, AppState>) -> Value {
    let _ = util::run("explorer.exe", &[&state.data.to_string_lossy()]);
    json!({ "ok": true })
}

fn main() {
    tauri::Builder::default()
        .plugin(tauri_plugin_dialog::init())
        .manage(AppState::new())
        .setup(|app| {
            let _ = WebviewWindowBuilder::new(app, "overlay", WebviewUrl::App("overlay.html".into()))
                .title("LarpX Overlay")
                .inner_size(430.0, 190.0)
                .decorations(false)
                .transparent(true)
                .always_on_top(true)
                .skip_taskbar(true)
                .resizable(false)
                .shadow(false)
                .visible(false)
                .focused(false)
                .build();
            Ok(())
        })
        .invoke_handler(tauri::generate_handler![
            ui_ready,
            overlay_toggle,
            chat_send,
            community::uchat_get,
            community::uchat_set,
            users::register_user,
            mqtt::mqtt_start,
            mqtt::mqtt_publish,
            update::install_update,
            telemetry::telemetry_register,
            telemetry::telemetry_heartbeat,
            telemetry::telemetry_event,
            telemetry::telemetry_summary,
            owner_code,
            is_owner_pc,
            anymodel_chat,
            feedback_send,
            quit_app,
            bootstrap,
            save_settings,
            app_log,
            open_data_folder,
            // launch / runners
            launch::scan_runners_cmd,
            launch::find_game_dir_cmd,
            launch::get_profile,
            launch::save_profile,
            launch::launch_game_cmd,
            launch::game_status,
            launch::stop_game,
            launch::read_play_log_cmd,
            launch::warm_shaders_cmd,
            launch::add_runner_folder,
            launch::set_runtime_cmd,
            // system
            sys::processes_cmd,
            sys::system_info,
            sys::quick_metrics,
            sys::overlays_scan,
            sys::overlays_disable,
            sys::vram_candidates,
            sys::close_pids,
            sys::vodka_rt_off_cmd,
            sys::turbo_cmd,
            // tweaks & setups
            tweaks::get_tweaks,
            tweaks::apply_tweaks,
            tweaks::rollback_tweaks,
            tweaks::setups_list,
            tweaks::setup_save,
            tweaks::setup_apply,
            tweaks::setup_delete,
            // maintenance
            maint::shaders_scan,
            maint::shaders_import,
            maint::integrity_cmd,
            maint::integrity_fix,
            maint::disk_report,
            maint::disk_clear,
            maint::vault_list,
            maint::vault_apply,
            maint::saves_install,
            maint::stats_cmd,
            maint::check_update,
            maint::open_url,
            maint::open_folder,
            maint::dlss5_info,
            maint::report_cmd,
            maint::crash_diag,
            maint::crash_fix,
            maint::self_diagnostics,
            maint::crash_summary,
            // hybrid multi-language helpers
            hybrid::hybrid_status,
            hybrid::hybrid_run,
            hybrid::hybrid_plugins,
            hybrid::hybrid_run_plugin,
        ])
        .run(tauri::generate_context!())
        .expect("error while running LarpX Next");
}
