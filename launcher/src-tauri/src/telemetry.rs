//! Собственная телеметрия LarpX Next: установки, уникальные устройства,
//! DAU/WAU/MAU, онлайн по минутам, версии, платформы, раннеры, события.
//! Анонимно: случайный equipment-tag + агрегаты, без путей, имён и — по возможности — без IP.
use crate::{mqtt, net, state::{AppState, APP_VERSION}};
use serde_json::{json, Map, Value};
use std::collections::BTreeMap;
use std::sync::Mutex;
use std::time::{SystemTime, UNIX_EPOCH};

const KEY_PREFIX: &str = "larpx_telemetry_v1_";
const MAX_SEEN: usize = 20_000;

static CACHE: Mutex<Option<(i64, Value)>> = Mutex::new(None);
static SUMMARY_CACHE: Mutex<Option<(i64, usize, Value)>> = Mutex::new(None);

fn now() -> i64 {
    SystemTime::now().duration_since(UNIX_EPOCH).map(|d| d.as_secs() as i64).unwrap_or(0)
}

fn day_key(ts: i64) -> String { (ts / 86400).to_string() }

fn key_for(day: &str) -> String { format!("{}{}", KEY_PREFIX, day) }

pub fn valid_tag(tag: &str) -> bool {
    tag.len() >= 8 && tag.len() <= 40 && tag.chars().all(|c| c.is_ascii_alphanumeric() || c == '_' || c == '-')
}

fn bump(map: &mut Map<String, Value>, field: &str, by: i64) {
    let cur = map.get(field).and_then(|v| v.as_i64()).unwrap_or(0);
    map.insert(field.to_string(), json!(cur + by));
}

fn bump_in(day: &mut Map<String, Value>, section: &str, field: &str, by: i64) {
    let obj = day.entry(section.to_string()).or_insert_with(|| json!({}));
    if let Some(m) = obj.as_object_mut() { bump(m, field, by); }
}

fn trim_clean(s: &str, max: usize) -> String {
    s.chars().filter(|c| c.is_ascii_alphanumeric() || matches!(c, '/' | '.' | '_' | '-' | ' ')).take(max).collect()
}

/// Аггрегирует одно событие в дневной документ (чистая функция — покрывается тестами).
pub fn apply_event(day: &mut Map<String, Value>, kind: &str, tag: &str, doc: &Value, ts: i64) {
    let ver = trim_clean(doc["v"].as_str().unwrap_or(APP_VERSION), 24);
    let os = trim_clean(doc["os"].as_str().unwrap_or("windows"), 24);
    let arch = trim_clean(doc["arch"].as_str().unwrap_or("x64"), 8);
    let day_s = day_key(ts);
    let first = doc["first"].as_bool().unwrap_or(false);
    let seen = day
        .entry("seen".to_string())
        .or_insert_with(|| json!({}));
    let seen_map = seen.as_object_mut().unwrap();
    if !seen_map.contains_key(tag) && seen_map.len() >= MAX_SEEN {
        return;
    }
    let user = seen_map.entry(tag.to_string()).or_insert_with(|| json!({}));
    let is_install = kind == "install";
    let new_install = is_install && !user.get("i").and_then(|v| v.as_bool()).unwrap_or(false);
    if is_install { user["i"] = json!(true); }
    user["l"] = json!(ts);
    if first || is_install { user["f"] = json!(ts); }
    user["v"] = json!(ver);
    user["o"] = json!(os);
    user["a"] = json!(arch);

    bump_in(day, "pv", "opens", 1);
    bump_in(day, "pv", &format!("v|{}", ver), 1);
    bump_in(day, "pv", &format!("os|{}|{}", os, arch), 1);
    if new_install {
        bump_in(day, "pv", "installs", 1);
        bump_in(day, "pv", &format!("iv|{}", ver), 1);
        bump_in(day, "pv", &format!("io|{}|{}", os, arch), 1);
    }
    // Часовые бакеты онлайна (UTC): сколько разных устройств было активно в этот час.
    if doc["hb"].as_bool().unwrap_or(false) || is_install {
        let hour = format!("h{}", (ts % 86400) / 3600);
        let hours = day.entry("hours".to_string()).or_insert_with(|| json!({}));
        if let Some(hm) = hours.as_object_mut() {
            let e = hm.entry(hour).or_insert_with(|| json!({"u": [], "n": 0}));
            if let Some(us) = e.get_mut("u").and_then(|u| u.as_array_mut()) {
                if us.len() < 4096 && !us.iter().any(|x| x.as_str() == Some(tag)) { us.push(json!(tag)); }
            }
            bump(e.as_object_mut().unwrap(), "n", 1);
        }
    }
    if kind == "event" || kind == "launch" || kind == "error" {
        let name = trim_clean(doc["n"].as_str().unwrap_or(""), 40);
        let runner = trim_clean(doc["r"].as_str().unwrap_or(""), 16);
        let ev = if doc["name"].is_string() { trim_clean(doc["name"].as_str().unwrap_or(""), 40) } else { name };
        if !ev.is_empty() {
            bump_in(day, "ev", &format!("{}|{}", ev, ver), 1);
        }
        if !runner.is_empty() {
            bump_in(day, "rv", &format!("{}|{}", runner, ver), 1);
        }
    }
    // Бэкенд-составляющие в разрезе версий (для процентилей и cron-производных).
    bump_in(day, "dx", &format!("v|{}", ver), 1);
    day.insert("_day".to_string(), json!(day_s));
}

/// Параллельная загрузка дневных документов (до 10 потоков), порядок сохраняется.
fn fetch_docs(days: &[String]) -> Vec<Map<String, Value>> {
    use std::sync::atomic::{AtomicUsize, Ordering};
    let n = days.len();
    let out: Vec<Mutex<Option<Map<String, Value>>>> = (0..n).map(|_| Mutex::new(None)).collect();
    let next = AtomicUsize::new(0);
    let workers = n.min(10);
    std::thread::scope(|s| {
        for _ in 0..workers {
            s.spawn(|| loop {
                let i = next.fetch_add(1, Ordering::SeqCst);
                if i >= n { break; }
                let doc = reqwest::blocking::Client::builder()
                    .timeout(std::time::Duration::from_secs(8))
                    .local_address(std::net::IpAddr::V4(std::net::Ipv4Addr::UNSPECIFIED))
                    .user_agent("LarpXNext")
                    .build()
                    .map(|c| fetch_doc(&c, &days[i]))
                    .unwrap_or_default();
                if let Ok(mut g) = out[i].lock() { *g = Some(doc); }
            });
        }
    });
    out.into_iter().map(|m| m.into_inner().ok().flatten().unwrap_or_default()).collect()
}

fn fetch_doc(c: &reqwest::blocking::Client, day: &str) -> Map<String, Value> {
    let url = format!("https://textdb.online/{}", key_for(day));
    let txt = c.get(&url).send().and_then(|r| r.text()).unwrap_or_default();
    match serde_json::from_str::<Value>(txt.trim()) {
        Ok(Value::Object(m)) => normalise(m, day),
        _ => Map::new(),
    }
}

fn normalise(mut m: Map<String, Value>, day: &str) -> Map<String, Value> {
    for sec in ["pv", "ev", "rv", "dx"] {
        if !m.contains_key(sec) { m.insert(sec.to_string(), json!({})); }
    }
    if !m.contains_key("hours") { m.insert("hours".to_string(), json!({})); }
    if !m.contains_key("seen") { m.insert("seen".to_string(), json!({})); }
    m.insert("_day".to_string(), json!(day));
    m
}

/// Монотонная метка события внутри дневного документа: гарантирует рост ключей MQTT в пределах дня.
fn next_ts(doc: &Map<String, Value>) -> i64 {
    let prev = doc.get("_ts").and_then(|v| v.as_i64()).unwrap_or(0);
    now().max(prev + 1)
}

fn store_doc(c: &reqwest::blocking::Client, day: &str, m: &Map<String, Value>, ts: i64) -> bool {
    let mut doc = m.clone();
    doc.remove("_day");
    doc.insert("_ts".to_string(), json!(ts));
    let value = Value::Object(doc).to_string();
    if value.len() > 280_000 { return false; }
    let body = format!("value={}", net::urlenc(&value));
    c.post(&format!("https://textdb.online/update/?key={}", key_for(day)))
        .header(reqwest::header::CONTENT_TYPE, "application/x-www-form-urlencoded")
        .body(body)
        .send()
        .map(|r| r.status().is_success())
        .unwrap_or(false)
}

fn recompute_cache(day: &Map<String, Value>) {
    if let Ok(mut g) = CACHE.lock() {
        let mut prev = g.clone().map(|(_, v)| v).unwrap_or_else(|| json!({}));
        let total = day
            .get("seen")
            .and_then(|s| s.as_object())
            .map(|s| s.len() as i64)
            .unwrap_or(0);
        let installs = day
            .get("seen")
            .and_then(|s| s.as_object())
            .map(|s| s.values().filter(|u| u.get("i").and_then(|v| v.as_bool()).unwrap_or(false)).count() as i64)
            .unwrap_or(0);
        prev["total"] = json!(total);
        prev["installs"] = json!(installs);
        prev["day"] = json!(day.get("_day"));
        *g = Some((now(), prev));
    }
}

pub fn cached() -> Value {
    CACHE.lock().ok().and_then(|g| g.as_ref().map(|(_, v)| v.clone())).unwrap_or(json!({"total": 0, "installs": 0}))
}

/// Регистрация установки/запуска в дневном хранилище. Возвращает `{ok, total, installs, new_install}`.
#[tauri::command]
pub async fn telemetry_register(state: tauri::State<'_, AppState>, tag: String, app_version: String, os: String, arch: String, first: bool) -> Result<Value, String> {
    if !state.cfg.lock().map(|c| c.telemetry).unwrap_or(true) {
        return Ok(json!({"ok": false, "disabled": true}));
    }
    if !valid_tag(&tag) {
        return Ok(json!({"ok": false, "error": "bad tag"}));
    }
    tauri::async_runtime::spawn_blocking(move || {
        let c = net::client(12, Some("LarpXNext"));
        let d = day_key(now());
        let os = if os.trim().is_empty() { crate::sys::windows_version() } else { os };
        let mut doc = fetch_doc(&c, &d);
        let ts = next_ts(&doc);
        let payload = json!({"tag": tag, "v": app_version, "os": os, "arch": arch, "first": first, "ts": ts, "app": APP_VERSION});
        apply_event(&mut doc, "install", &tag, &payload, ts);
        let new_install = first;
        let ok = store_doc(&c, &d, &doc, ts);
        let total = doc.get("seen").and_then(|s| s.as_object()).map(|s| s.len() as i64).unwrap_or(0);
        let installs = doc.get("seen").and_then(|s| s.as_object()).map(|s| s.values().filter(|u| u.get("i").and_then(|v| v.as_bool()).unwrap_or(false)).count() as i64).unwrap_or(0);
        recompute_cache(&doc);
        let public_doc = json!({"d": d, "t": total, "i": installs, "ts": ts, "v": APP_VERSION});
        mqtt::telemetry_publish("online", &public_doc);
        mqtt::telemetry_publish("install", &payload);
        json!({"ok": ok, "total": total, "installs": installs, "new_install": new_install && ok, "day": d})
    })
    .await
    .map_err(|e| e.to_string())
}

/// Короткий heartbeat: устройство живо, онлайн-бакет часа, версия платформы.
#[tauri::command]
pub async fn telemetry_heartbeat(state: tauri::State<'_, AppState>, tag: String, app_version: String, os: String, arch: String) -> Result<Value, String> {
    if !state.cfg.lock().map(|c| c.telemetry).unwrap_or(true) {
        return Ok(json!({"ok": false, "disabled": true}));
    }
    if !valid_tag(&tag) { return Ok(json!({"ok": false, "error": "bad tag"})); }
    tauri::async_runtime::spawn_blocking(move || {
        let c = net::client(12, Some("LarpXNext"));
        let d = day_key(now());
        let os = if os.trim().is_empty() { crate::sys::windows_version() } else { os };
        let mut doc = fetch_doc(&c, &d);
        let ts = next_ts(&doc);
        let payload = json!({"tag": tag, "v": app_version, "os": os, "arch": arch, "hb": true, "ts": ts});
        apply_event(&mut doc, "heartbeat", &tag, &payload, ts);
        let ok = store_doc(&c, &d, &doc, ts);
        recompute_cache(&doc);
        mqtt::telemetry_publish("heartbeat", &payload);
        json!({"ok": ok, "day": d})
    })
    .await
    .map_err(|e| e.to_string())
}

/// Дискретное продуктовое событие (запуск игры, смена раннера, ошибка …).
pub fn event_blocking(tag: &str, name: &str, runner: &str, app_version: &str, os: &str, extra: Option<&str>) {
    if !valid_tag(tag) || name.is_empty() { return; }
    let tag = tag.to_string();
    let name = name.to_string();
    let runner = runner.to_string();
    let app_version = app_version.to_string();
    let os = os.to_string();
    let extra = extra.map(|s| s.to_string());
    let _ = std::thread::Builder::new().name("telemetry-ev".into()).spawn(move || {
        let c = net::client(10, Some("LarpXNext"));
        let d = day_key(now());
        let mut doc = fetch_doc(&c, &d);
        let ts = next_ts(&doc);
        let payload = json!({"tag": tag, "v": app_version, "os": os, "n": name, "name": name, "r": runner, "x": extra, "ts": ts});
        apply_event(&mut doc, "event", &tag, &payload, ts);
        let _ = store_doc(&c, &d, &doc, ts);
        recompute_cache(&doc);
        mqtt::telemetry_publish("event", &payload);
    });
}

#[tauri::command]
pub fn telemetry_event(state: tauri::State<'_, AppState>, tag: String, name: String, runner: String, extra: Option<String>) -> Value {
    if !state.cfg.lock().map(|c| c.telemetry).unwrap_or(true) {
        return json!({"ok": false, "disabled": true});
    }
    let os = std::env::consts::OS.to_string();
    event_blocking(&tag, &name, &runner, APP_VERSION, &os, extra.as_deref());
    json!({"ok": true})
}

/// Сводный отчёт за N последних дней: уникальные, установки, онлайн, версии, ОС, события, раннеры.
#[tauri::command]
pub async fn telemetry_summary(days: u32, force: Option<bool>) -> Result<Value, String> {
    let days = days.clamp(1, 60) as usize;
    let force = force.unwrap_or(false);
    if !force {
        if let Ok(g) = SUMMARY_CACHE.lock() {
            if let Some((at, d, v)) = g.as_ref() {
                if *d == days && now() - *at < 45 {
                    return Ok(v.clone());
                }
            }
        }
    }
    tauri::async_runtime::spawn_blocking(move || {
        let c = net::client(15, Some("LarpXNext"));
        let base = now();
        let mut per_day: Vec<Value> = Vec::new();
        let mut all_users: std::collections::HashSet<String> = std::collections::HashSet::new();
        let mut versions: BTreeMap<String, i64> = BTreeMap::new();
        let mut oses: BTreeMap<String, i64> = BTreeMap::new();
        let mut events: BTreeMap<String, i64> = BTreeMap::new();
        let mut runners: BTreeMap<String, i64> = BTreeMap::new();
        let mut online_hours: Vec<(i64, i64)> = Vec::new();
        let mut day_sets: Vec<std::collections::HashSet<String>> = Vec::new();
        let mut install_users: std::collections::HashSet<String> = std::collections::HashSet::new();
        let mut total_opens = 0i64;
        // Загружаем дни параллельно: один недоступный ключ не тормозит сводку.
        let day_list: Vec<String> = (0..days).rev().map(|i| day_key(base - (i as i64) * 86400)).collect();
        let docs: Vec<Map<String, Value>> = fetch_docs(&day_list);
        for (i, d) in day_list.iter().enumerate() {
            let doc = docs.get(i).cloned().unwrap_or_default();
            let seen = doc.get("seen").and_then(|s| s.as_object()).cloned().unwrap_or_default();
            let installs_today = seen.values().filter(|u| u.get("i").and_then(|v| v.as_bool()).unwrap_or(false)).count() as i64;
            let opens = doc.get("pv").and_then(|p| p.get("opens")).and_then(|v| v.as_i64()).unwrap_or(0);
            let new_installs = doc.get("pv").and_then(|p| p.get("installs")).and_then(|v| v.as_i64()).unwrap_or(0);
            total_opens += opens;
            let mut today: std::collections::HashSet<String> = std::collections::HashSet::new();
            for (k, u) in &seen {
                all_users.insert(k.clone());
                today.insert(k.clone());
                if u.get("i").and_then(|v| v.as_bool()).unwrap_or(false) { install_users.insert(k.clone()); }
            }
            day_sets.push(today);
            if let Some(pv) = doc.get("pv").and_then(|p| p.as_object()) {
                for (k, v) in pv {
                    let n = v.as_i64().unwrap_or(0);
                    if let Some(tag) = k.strip_prefix("v|") {
                        *versions.entry(tag.to_string()).or_insert(0) += n;
                    } else if let Some(tag) = k.strip_prefix("os|") {
                        *oses.entry(tag.to_string()).or_insert(0) += n;
                    }
                }
            }
            if let Some(ev) = doc.get("ev").and_then(|e| e.as_object()) {
                for (k, v) in ev {
                    *events.entry(k.clone()).or_insert(0) += v.as_i64().unwrap_or(0);
                }
            }
            if let Some(rv) = doc.get("rv").and_then(|e| e.as_object()) {
                for (k, v) in rv {
                    *runners.entry(k.clone()).or_insert(0) += v.as_i64().unwrap_or(0);
                }
            }
            if let Some(hrs) = doc.get("hours").and_then(|h| h.as_object()) {
                for (hk, hv) in hrs {
                    let hnum: i64 = hk.trim_start_matches('h').parse().unwrap_or(0);
                    let n = hv.get("n").and_then(|v| v.as_i64()).unwrap_or(0);
                    online_hours.push((d.parse::<i64>().unwrap_or(0) * 24 + hnum, n));
                }
            }
            per_day.push(json!({
                "day": d,
                "date": fmt_date(d.parse::<i64>().unwrap_or(0)),
                "users": seen.len(),
                "installs": installs_today,
                "opens": opens,
                "new_installs": new_installs
            }));
        }
        online_hours.sort_by_key(|x| x.0);
        let online_series: Vec<Value> = online_hours.iter().rev().take(48).rev().map(|(h, n)| json!({"h": h, "n": n})).collect();
        let peak = online_hours.iter().map(|(_, n)| *n).max().unwrap_or(0);
        let union_last = |n: usize| -> i64 {
            let mut u: std::collections::HashSet<&str> = std::collections::HashSet::new();
            for set in day_sets.iter().rev().take(n) {
                for k in set { u.insert(k.as_str()); }
            }
            u.len() as i64
        };
        json!({
            "ok": true,
            "version": APP_VERSION,
            "generated": base,
            "total_unique": all_users.len(),
            "total_installs": install_users.len(),
            "opens": total_opens,
            "dau": union_last(1),
            "wau": union_last(7),
            "mau": union_last(30),
            "peak_hour": peak,
            "online_series": online_series,
            "per_day": per_day,
            "versions": versions.into_iter().map(|(k, v)| json!({"k": k, "n": v})).collect::<Vec<_>>(),
            "platforms": oses.into_iter().map(|(k, v)| json!({"k": k, "n": v})).collect::<Vec<_>>(),
            "events": events.into_iter().map(|(k, v)| json!({"k": k, "n": v})).collect::<Vec<_>>(),
            "runners": runners.into_iter().map(|(k, v)| json!({"k": k, "n": v})).collect::<Vec<_>>(),
            "broker": {"connected": mqtt::is_connected(), "sent": mqtt::status().sent, "failures": mqtt::status().failures},
            "cache": cached()
        })
    })
    .await
    .map_err(|e| e.to_string())
    .map(|v| {
        if let Ok(mut g) = SUMMARY_CACHE.lock() {
            *g = Some((now(), days, v.clone()));
        }
        v
    })
}

fn fmt_date(days: i64) -> String {
    // days since 1970-01-01 → YYYY-MM-DD (алгоритм Говарда Хиннанта)
    let z = days + 719468;
    let era = if z >= 0 { z } else { z - 146096 } / 146097;
    let doe = (z - era * 146097) as i64;
    let yoe = (doe - doe / 1460 + doe / 36524 - doe / 146096) / 365;
    let y = yoe + era * 400;
    let doy = doe - (365 * yoe + yoe / 4 - yoe / 100);
    let mp = (5 * doy + 2) / 153;
    let d = doy - (153 * mp + 2) / 5 + 1;
    let m = if mp < 10 { mp + 3 } else { mp - 9 };
    let y = if m <= 2 { y + 1 } else { y };
    format!("{:04}-{:02}-{:02}", y, m, d)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn date_formatting_matches_calendar() {
        assert_eq!(fmt_date(0), "1970-01-01");
        assert_eq!(fmt_date(365), "1971-01-01");
        assert_eq!(fmt_date(19723), "2024-01-01");
    }

    #[test]
    fn apply_event_counts_install_once_per_device() {
        let mut day = Map::new();
        let doc = json!({"v": "3.9.0", "os": "windows", "arch": "x64", "first": true, "hb": true});
        apply_event(&mut day, "install", "uABCDEFGH1234", &doc, 1_700_000_000);
        apply_event(&mut day, "heartbeat", "uABCDEFGH1234", &json!({"v": "3.9.0", "os": "windows", "hb": true}), 1_700_000_100);
        let seen = day["seen"].as_object().unwrap();
        assert_eq!(seen.len(), 1);
        assert_eq!(day["pv"]["opens"].as_i64().unwrap(), 2);
        assert_eq!(day["pv"]["installs"].as_i64().unwrap(), 1);
        assert_eq!(day["hours"].as_object().unwrap().len(), 1);
    }

    #[test]
    fn events_are_aggregated() {
        let mut day = Map::new();
        apply_event(&mut day, "event", "uABCDEFGH1234", &json!({"v": "3.9.0", "name": "launch", "r": "vodka"}), 1_700_000_000);
        assert_eq!(day["ev"]["launch|3.9.0"].as_i64().unwrap(), 1);
        assert_eq!(day["rv"]["vodka|3.9.0"].as_i64().unwrap(), 1);
    }

    #[test]
    fn next_ts_is_monotonic() {
        let mut doc = Map::new();
        let first = next_ts(&doc);
        doc.insert("_ts".to_string(), json!(first));
        let second = next_ts(&doc);
        assert!(second > first);
    }

    #[test]
    fn fmt_date_handles_leap_day() {
        assert_eq!(fmt_date(19782), "2024-02-29");
    }

    #[test]
    fn tag_validation() {
        assert!(valid_tag("uABCDEFGH1234"));
        assert!(!valid_tag("short"));
        assert!(!valid_tag("bad tag with spaces"));
    }
}
