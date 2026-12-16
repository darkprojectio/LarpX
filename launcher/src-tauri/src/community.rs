use crate::net;
use serde_json::{json, Value};

const STORE_BASE: &str = "https://textdb.online";

fn store_url(key: &str) -> String {
    format!("{}/{}", STORE_BASE, key)
}

fn store_update_url(key: &str) -> String {
    format!("{}/update/?key={}", STORE_BASE, key)
}

#[tauri::command]
pub async fn uchat_get(key: String) -> Result<Value, String> {
    if !net::valid_key(&key) {
        return Ok(json!({"ok": false, "error": "bad key"}));
    }
    tauri::async_runtime::spawn_blocking(move || {
        let c = net::client(15, Some("LarpXNext"));
        match c.get(store_url(&key)).send() {
            Ok(r) => json!({"ok": true, "text": r.text().unwrap_or_default()}),
            Err(e) => json!({"ok": false, "error": e.to_string()}),
        }
    })
    .await
    .map_err(|e| e.to_string())
}

#[tauri::command]
pub async fn uchat_set(key: String, value: String) -> Result<Value, String> {
    if !net::valid_key(&key) {
        return Ok(json!({"ok": false, "error": "bad key"}));
    }
    if value.len() > 400_000 {
        return Ok(json!({"ok": false, "error": "too large"}));
    }
    tauri::async_runtime::spawn_blocking(move || {
        let c = net::client(20, Some("LarpXNext"));
        let body = format!("value={}", net::urlenc(&value));
        match c
            .post(store_update_url(&key))
            .header(reqwest::header::CONTENT_TYPE, "application/x-www-form-urlencoded")
            .body(body)
            .send()
        {
            Ok(r) => json!({"ok": r.status().is_success()}),
            Err(e) => json!({"ok": false, "error": e.to_string()}),
        }
    })
    .await
    .map_err(|e| e.to_string())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn store_urls_are_built_from_key() {
        assert_eq!(store_url("abc"), "https://textdb.online/abc");
        assert_eq!(store_update_url("abc"), "https://textdb.online/update/?key=abc");
    }
}
