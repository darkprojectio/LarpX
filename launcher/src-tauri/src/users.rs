use crate::net;
use serde_json::{json, Value};

const STORE_KEY: &str = "larpx_stats_users_2026";
const MAX_USERS: usize = 20_000;

fn valid_user_id(id: &str) -> bool {
    id.len() >= 8 && id.len() <= 64 && id.chars().all(|c| c.is_ascii_alphanumeric() || c == '_' || c == '-')
}

fn store_urls() -> (String, String) {
    (
        format!("https://textdb.online/{}", STORE_KEY),
        format!("https://textdb.online/update/?key={}", STORE_KEY),
    )
}

fn parse_users(txt: &str) -> serde_json::Map<String, Value> {
    match serde_json::from_str::<Value>(txt) {
        Ok(Value::Object(m)) => m,
        _ => serde_json::Map::new(),
    }
}

/// Регистрирует анонимный идентификатор устройства в общем счётчике
/// уникальных пользователей и возвращает актуальное количество.
#[tauri::command]
pub async fn register_user(user_id: String) -> Result<Value, String> {
    if !valid_user_id(&user_id) {
        return Ok(json!({"ok": false, "error": "bad id"}));
    }
    tauri::async_runtime::spawn_blocking(move || {
        let c = net::client(12, Some("LarpXNext"));
        let (get_url, upd_url) = store_urls();
        for _attempt in 0..2 {
            let txt = c.get(&get_url).send().and_then(|r| r.text()).unwrap_or_default();
            let mut map = parse_users(&txt);
            let is_new = !map.contains_key(&user_id);
            if is_new {
                if map.len() >= MAX_USERS {
                    return json!({"ok": true, "count": map.len(), "is_new": false, "full": true});
                }
                let now = std::time::SystemTime::now()
                    .duration_since(std::time::UNIX_EPOCH)
                    .map(|d| d.as_secs())
                    .unwrap_or(0);
                map.insert(user_id.clone(), json!(now));
                let value = Value::Object(map.clone()).to_string();
                let body = format!("value={}", net::urlenc(&value));
                let _ = c
                    .post(&upd_url)
                    .header(reqwest::header::CONTENT_TYPE, "application/x-www-form-urlencoded")
                    .body(body)
                    .send();
                // Проверяем, что запись не потерялась из-за одновременного обновления другими клиентами.
                let txt2 = c.get(&get_url).send().and_then(|r| r.text()).unwrap_or_default();
                let map2 = parse_users(&txt2);
                if map2.contains_key(&user_id) {
                    return json!({"ok": true, "count": map2.len(), "is_new": true});
                }
                continue;
            } else {
                return json!({"ok": true, "count": map.len(), "is_new": false});
            }
        }
        json!({"ok": false, "error": "write failed"})
    })
    .await
    .map_err(|e| e.to_string())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn user_id_validation() {
        assert!(valid_user_id("u12345678"));
        assert!(valid_user_id("abc-DEF_12345"));
        assert!(!valid_user_id("short"));
        assert!(!valid_user_id("bad id with spaces"));
        assert!(!valid_user_id(&"a".repeat(65)));
    }

    #[test]
    fn parse_users_handles_garbage_and_objects() {
        assert!(parse_users("").is_empty());
        assert!(parse_users("not json").is_empty());
        let m = parse_users(r#"{"u12345678":1765900000}"#);
        assert_eq!(m.len(), 1);
        assert!(m.contains_key("u12345678"));
    }

    #[test]
    fn store_urls_point_to_textdb() {
        let (get_url, upd_url) = store_urls();
        assert!(get_url.starts_with("https://textdb.online/"));
        assert!(upd_url.contains("update/?key="));
    }
}
