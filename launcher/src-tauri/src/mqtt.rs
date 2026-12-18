//! Публичный MQTT-брокер EMQX: единый транспорт присутствия и телеметрии.
//! Все топики — с префиксом `larpx/`. Публикуются только анонимный equipment-tag,
//! версия клиента, агрегаты и события запуска/ошибок (никаких путей и имён).
use serde_json::{json, Value};
use std::io::{Read, Write};
use std::net::{IpAddr, Ipv4Addr, SocketAddr, TcpStream, ToSocketAddrs};
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::mpsc::{sync_channel, SyncSender, TrySendError};
use std::sync::Mutex;
use std::time::Duration;

pub const HOST: &str = "broker.emqx.io";
pub const PORT: u16 = 1883;
pub const PREFIX: &str = "larpx/";

const TOP_INSTALL: &str = "larpx/stats/install";
const TOP_HEARTBEAT: &str = "larpx/stats/heartbeat";
const TOP_EVENT: &str = "larpx/stats/event";
const TOP_ONLINE: &str = "larpx/stats/online";

static TX: Mutex<Option<SyncSender<Out>>> = Mutex::new(None);
static STARTED: AtomicBool = AtomicBool::new(false);
static STATUS: Mutex<Option<Status>> = Mutex::new(None);

enum Out {
    Publish { topic: String, payload: Vec<u8>, retain: bool },
}

#[derive(Clone, Debug, Default)]
pub struct Status {
    pub connected: bool,
    pub sent: u64,
    pub failures: u64,
}

pub fn is_connected() -> bool {
    STATUS.lock().ok().and_then(|g| g.as_ref().map(|s| s.connected)).unwrap_or(false)
}

pub fn status() -> Status {
    STATUS.lock().ok().and_then(|g| g.clone()).unwrap_or_default()
}

fn set_connected(v: bool) {
    if let Ok(mut g) = STATUS.lock() {
        let mut s = g.clone().unwrap_or_default();
        s.connected = v;
        *g = Some(s);
    }
}

fn bump(sent: bool) {
    if let Ok(mut g) = STATUS.lock() {
        let mut s = g.clone().unwrap_or_default();
        if sent { s.sent += 1 } else { s.failures += 1 }
        *g = Some(s);
    }
}

fn encode_len(mut n: usize, out: &mut Vec<u8>) {
    loop {
        let mut b = (n % 128) as u8;
        n /= 128;
        if n > 0 { b |= 0x80; }
        out.push(b);
        if n == 0 { break; }
    }
}

fn push_str(out: &mut Vec<u8>, s: &str) { push_field(out, s.as_bytes()); }

fn push_field(out: &mut Vec<u8>, s: &[u8]) {
    out.push((s.len() >> 8) as u8);
    out.push((s.len() & 0xff) as u8);
    out.extend_from_slice(s);
}

fn packet(first: u8, body: &[u8]) -> Vec<u8> {
    let mut out = vec![first];
    encode_len(body.len(), &mut out);
    out.extend_from_slice(body);
    out
}

fn connect_packet() -> Vec<u8> {
    let n = std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .map(|d| d.as_nanos() as u64)
        .unwrap_or(0);
    let cid = format!("larpx-{:x}{:x}", n & 0xffffffff, (n >> 32) & 0xffff);
    let mut body = Vec::new();
    push_str(&mut body, "MQTT");
    body.push(4);
    body.push(0x02);
    body.push(0); body.push(30);
    push_str(&mut body, &cid);
    packet(0x10, &body)
}

fn subscribe_packet(topics: &[&str]) -> Vec<u8> {
    let mut body = vec![0x00, 0x01];
    for t in topics {
        push_str(&mut body, t);
        body.push(0);
    }
    packet(0x82, &body)
}

/// Публикация QoS 0. Если retain=false — обычное сообщение, иначе retained-запись.
#[allow(dead_code)]
pub fn publish_raw(stream: &mut TcpStream, topic: &str, payload: &[u8], retain: bool) -> std::io::Result<()> {
    let mut body = Vec::with_capacity(topic.len() + payload.len() + 2);
    push_field(&mut body, topic.as_bytes());
    body.extend_from_slice(payload);
    let first = if retain { 0x31 } else { 0x30 };
    let pkt = packet(first, &body);
    stream.write_all(&pkt)?;
    stream.flush()
}

fn connect_tcp() -> std::io::Result<TcpStream> {
    let addrs: Vec<SocketAddr> = (HOST, PORT)
        .to_socket_addrs()?
        .filter(|a| matches!(a.ip(), IpAddr::V4(_)))
        .collect();
    let mut last = std::io::Error::new(std::io::ErrorKind::Other, "no ipv4 address");
    for a in addrs {
        match TcpStream::connect_timeout(&a, Duration::from_secs(8)) {
            Ok(s) => return Ok(s),
            Err(e) => last = e,
        }
    }
    let _ = Ipv4Addr::UNSPECIFIED;
    Err(last)
}

fn read_remaining<R: Read>(r: &mut R) -> std::io::Result<usize> {
    let mut mult = 1usize;
    let mut val = 0usize;
    for _ in 0..4 {
        let mut b = [0u8; 1];
        r.read_exact(&mut b)?;
        val += ((b[0] & 0x7f) as usize) * mult;
        if b[0] & 0x80 == 0 { return Ok(val); }
        mult *= 128;
    }
    Err(std::io::Error::new(std::io::ErrorKind::InvalidData, "bad remaining length"))
}

pub fn valid_topic(topic: &str) -> bool {
    topic.starts_with(PREFIX)
        && topic.len() <= 220
        && !topic.contains('#')
        && !topic.contains('+')
        && !topic.chars().any(|c| c == '\0' || c.is_whitespace())
}

/// Публикация в фоне (не блокирует UI). Возвращает false, если очередь недоступна.
pub fn publish_async(topic: &str, payload: &str, retain: bool) -> bool {
    if !valid_topic(topic) || payload.len() > 200_000 { return false; }
    if let Ok(g) = TX.lock() {
        if let Some(tx) = g.as_ref() {
            match tx.try_send(Out::Publish { topic: topic.to_string(), payload: payload.as_bytes().to_vec(), retain }) {
                Ok(()) => return true,
                Err(TrySendError::Full(_)) => { bump(false); return false; }
                Err(TrySendError::Disconnected(_)) => {}
            }
        }
    }
    false
}

fn emit_line(app: &tauri::AppHandle, topic: &str, payload: &[u8]) {
    let text = String::from_utf8_lossy(payload).to_string();
    if let Some(uid) = topic.strip_prefix("larpx/stats/u/") {
        let _ = tauri::Emitter::emit(app, "uchat-event", json!({
            "kind": "user", "topic": topic, "id": uid, "payload": text, "retained": true
        }));
        return;
    }
    if let Some(rest) = topic.strip_prefix("larpx/stats/") {
        if let Ok(v) = serde_json::from_str::<Value>(&text) {
            let _ = tauri::Emitter::emit(app, "telemetry-ack", json!({"kind": rest, "data": v}));
        }
        return;
    }
    let kind = if topic.starts_with("larpx/uchat/msg/") { "msg" }
        else if topic == "larpx/uchat/meta" { "meta" }
        else if topic.starts_with("larpx/uchat/presence/") { "presence" }
        else if topic.starts_with("larpx/uchat/typing/") { "typing" }
        else if topic.starts_with("larpx/uchat/online/") { "online" }
        else { return; };
    let id = topic.rsplit('/').next().unwrap_or("").to_string();
    let _ = tauri::Emitter::emit(app, "uchat-event", json!({
        "kind": kind, "topic": topic, "id": id, "payload": text
    }));
}

/// Запуск фонового MQTT-воркера (один раз за процесс).
pub fn start(app: tauri::AppHandle) -> Value {
    if STARTED.swap(true, Ordering::SeqCst) {
        return json!({"ok": true, "already": true});
    }
    let (tx, rx) = sync_channel::<Out>(512);
    if let Ok(mut g) = TX.lock() { *g = Some(tx); }
    std::thread::spawn(move || loop {
        let mut stream = match connect_tcp() {
            Ok(s) => s,
            Err(_) => {
                set_connected(false);
                let _ = tauri::Emitter::emit(&app, "uchat-event", json!({"kind": "status", "connected": false}));
                std::thread::sleep(Duration::from_secs(3));
                continue;
            }
        };
        let _ = stream.set_read_timeout(Some(Duration::from_secs(12)));
        let _ = stream.set_write_timeout(Some(Duration::from_secs(8)));
        let _ = stream.write_all(&connect_packet());
        let _ = stream.flush();
        let mut hdr = [0u8; 1];
        if stream.read_exact(&mut hdr).is_err() || hdr[0] != 0x20 {
            set_connected(false);
            std::thread::sleep(Duration::from_secs(3));
            continue;
        }
        let rl = match read_remaining(&mut stream) { Ok(n) => n, Err(_) => continue };
        let mut skip = vec![0u8; rl];
        if stream.read_exact(&mut skip).is_err() { continue; }
        let topics = [
            "larpx/uchat/msg/#",
            "larpx/uchat/meta",
            "larpx/uchat/presence/#",
            "larpx/uchat/typing/#",
            "larpx/uchat/online/#",
            "larpx/stats/u/#",
        ];
        if stream.write_all(&subscribe_packet(&topics)).is_err() { continue; }
        let _ = stream.flush();
        set_connected(true);
        let _ = tauri::Emitter::emit(&app, "uchat-event", json!({"kind": "status", "connected": true}));
        let mut last_rx = std::time::Instant::now();
        let mut last_ping = std::time::Instant::now();
        'conn: loop {
            while let Ok(Out::Publish { topic, payload, retain }) = rx.try_recv() {
                if !valid_topic(&topic) { continue; }
                let mut body = Vec::with_capacity(topic.len() + payload.len() + 2);
                push_field(&mut body, topic.as_bytes());
                body.extend_from_slice(&payload);
                let pkt = packet(if retain { 0x31 } else { 0x30 }, &body);
                match stream.write_all(&pkt).and_then(|_| stream.flush()) {
                    Ok(()) => { bump(true); last_rx = std::time::Instant::now(); }
                    Err(_) => { bump(false); break 'conn; }
                }
            }
            let mut first = [0u8; 1];
            match stream.read_exact(&mut first) {
                Ok(()) => {
                    let rl = match read_remaining(&mut stream) { Ok(n) if n <= 500_000 => n, _ => break };
                    let mut body = vec![0u8; rl];
                    if stream.read_exact(&mut body).is_err() { break; }
                    last_rx = std::time::Instant::now();
                    if first[0] >> 4 == 3 && body.len() >= 2 {
                        let tlen = ((body[0] as usize) << 8) | body[1] as usize;
                        if tlen + 2 <= body.len() {
                            let topic = String::from_utf8_lossy(&body[2..2 + tlen]).to_string();
                            emit_line(&app, &topic, &body[2 + tlen..]);
                        }
                    }
                }
                Err(e) if e.kind() == std::io::ErrorKind::WouldBlock || e.kind() == std::io::ErrorKind::TimedOut => {
                    if last_rx.elapsed() > Duration::from_secs(60) || last_ping.elapsed() > Duration::from_secs(20) {
                        last_ping = std::time::Instant::now();
                        if stream.write_all(&[0xC0, 0x00]).and_then(|_| stream.flush()).is_err() { break; }
                    }
                }
                Err(_) => break,
            }
        }
        set_connected(false);
        let _ = tauri::Emitter::emit(&app, "uchat-event", json!({"kind": "status", "connected": false}));
        std::thread::sleep(Duration::from_secs(2));
    });
    json!({"ok": true})
}

#[tauri::command]
pub fn mqtt_start(app: tauri::AppHandle) -> Value { start(app) }

#[tauri::command]
pub fn mqtt_publish(topic: String, payload: String, retain: bool) -> Value {
    if !valid_topic(&topic) { return json!({"ok": false, "error": "bad topic"}); }
    if payload.len() > 200_000 { return json!({"ok": false, "error": "too large"}); }
    if publish_async(&topic, &payload, retain) { json!({"ok": true}) }
    else { json!({"ok": false, "error": "not connected"}) }
}

/// Публикует телеметрическое событие через тот же транспорт.
pub fn telemetry_publish(kind: &str, doc: &Value) -> bool {
    let topic = match kind {
        "install" => TOP_INSTALL,
        "heartbeat" => TOP_HEARTBEAT,
        "event" => TOP_EVENT,
        "online" => TOP_ONLINE,
        _ => return false,
    };
    publish_async(topic, &doc.to_string(), kind == "online")
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn remaining_length_encoding() {
        let mut v = Vec::new();
        encode_len(127, &mut v);
        assert_eq!(v, vec![127]);
        v.clear();
        encode_len(128, &mut v);
        assert_eq!(v, vec![0x80, 0x01]);
        v.clear();
        encode_len(16383, &mut v);
        assert_eq!(v, vec![0xff, 0x7f]);
    }

    #[test]
    fn topic_validation() {
        assert!(valid_topic("larpx/uchat/msg/m1"));
        assert!(!valid_topic("other/topic"));
        assert!(!valid_topic("larpx/uchat/msg/#"));
        assert!(!valid_topic("larpx/uchat/msg/a b"));
    }

}
