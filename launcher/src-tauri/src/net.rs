use std::net::{IpAddr, Ipv4Addr};
use std::time::Duration;

/// Единая точка создания HTTP-клиентов.
/// Принудительно использует IPv4: в РФ у части провайдеров IPv6 ломает соединения.
pub fn client(timeout_secs: u64, user_agent: Option<&str>) -> reqwest::blocking::Client {
    let mut builder = reqwest::blocking::Client::builder()
        .local_address(IpAddr::V4(Ipv4Addr::UNSPECIFIED))
        .timeout(Duration::from_secs(timeout_secs));
    if let Some(ua) = user_agent {
        builder = builder.user_agent(ua);
    }
    builder.build().unwrap_or_else(|_| reqwest::blocking::Client::new())
}

/// Кодирование application/x-www-form-urlencoded.
pub fn urlenc(s: &str) -> String {
    let mut out = String::with_capacity(s.len());
    for b in s.as_bytes() {
        let c = *b;
        if c.is_ascii_alphanumeric() || matches!(c, b'-' | b'_' | b'.' | b'~') {
            out.push(c as char);
        } else {
            out.push_str(&format!("%{:02X}", c));
        }
    }
    out
}

/// Допустимый ключ хранилища общего чата: латиница/цифры/_/- до 60 символов.
pub fn valid_key(key: &str) -> bool {
    !key.is_empty() && key.len() <= 60 && key.chars().all(|c| c.is_ascii_alphanumeric() || c == '_' || c == '-')
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn urlenc_encodes_special_chars() {
        assert_eq!(urlenc("a b+={}"), "a%20b%2B%3D%7B%7D");
        assert_eq!(urlenc("Привет"), "%D0%9F%D1%80%D0%B8%D0%B2%D0%B5%D1%82");
    }

    #[test]
    fn key_validation() {
        assert!(valid_key("larpx_uchat_main_2026"));
        assert!(valid_key("key-1"));
        assert!(!valid_key(""));
        assert!(!valid_key("bad key"));
        assert!(!valid_key(&"a".repeat(61)));
        assert!(!valid_key("../../etc"));
    }
}
