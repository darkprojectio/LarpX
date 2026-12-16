//! Минимальный MQTT 3.1.1 клиент поверх TCP для реального времени:
//! общий чат, присутствие, печатает…, метаданные и счётчик уникальных пользователей.
//! Брокер: публичный EMQX (broker.emqx.io:1883), топики с префиксом `larpx/`.
use serde_json::{json, Value};
use std::io::{Read, Write};
use std::net::{IpAddr, Ipv4Addr, SocketAddr, TcpStream, ToSocketAddrs};
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::Mutex;
use std::time::Duration;
use tauri::Emitter;

const HOST: &str = "broker.emqx.io";
const PORT: u16 = 1883;
const PREFIX: &str = "larpx/";

static STARTED: AtomicBool = AtomicBool::new(false);
static WRITER: Mutex<Option<TcpStream>> = Mutex::new(None);

fn encode_len(mut n: usize, out: &mut Vec<u8>) {
    loop {
        let mut b = (n % 128) as u8;
        n /= 128;
        if n > 0 {
            b |= 0x80;
        }
        out.push(b);
        if n == 0 {
            break;
        }
    }
}

fn push_str(out: &mut Vec<u8>, s: &str) {
    out.push((s.len() >> 8) as u8);
    out.push((s.len() & 0xff) as u8);
    out.extend_from_slice(s.as_bytes());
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
    body.push(4); // protocol level 3.1.1
    body.push(0x02); // clean session
    body.push(0); // keepalive hi
    body.push(30); // keepalive lo
    push_str(&mut body, &cid);
    packet(0x10, &body)
}

fn subscribe_packet(topics: &[&str]) -> Vec<u8> {
    let mut body = vec![0x00, 0x01]; // packet id 1
    for t in topics {
        push_str(&mut body, t);
        body.push(0); // QoS 0
    }
    packet(0x82, &body)
}

/// Публикация QoS 0. Если retain=false — обычное сообщение, иначе retained-запись.
pub fn publish_raw(stream: &mut TcpStream, topic: &str, payload: &[u8], retain: bool) -> std::io::Result<()> {
    let mut body = Vec::new();
    push_str(&mut body, topic);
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
        if b[0] & 0x80 == 0 {
            return Ok(val);
        }
        mult *= 128;
    }
    Err(std::io::Error::new(std::io::ErrorKind::InvalidData, "bad remaining length"))
}

fn topic_kind(topic: &str) -> Option<(&'static str, String)> {
    if let Some(id) = topic.strip_prefix("larpx/uchat/msg/") {
        return Some(("msg", id.to_string()));
    }
    if topic == "larpx/uchat/meta" {
        return Some(("meta", String::new()));
    }
    if let Some(uid) = topic.strip_prefix("larpx/uchat/presence/") {
        return Some(("presence", uid.to_string()));
    }
    if let Some(uid) = topic.strip_prefix("larpx/uchat/typing/") {
        return Some(("typing", uid.to_string()));
    }
    if let Some(uid) = topic.strip_prefix("larpx/stats/u/") {
        return Some(("user", uid.to_string()));
    }
    None
}

/// Запускает постоянное подключение к брокеру в фоне (один раз за процесс).
#[tauri::command]
pub fn mqtt_start(app: tauri::AppHandle) -> Value {
    if STARTED.swap(true, Ordering::SeqCst) {
        return json!({"ok": true, "already": true});
    }
    std::thread::spawn(move || loop {
        let mut stream = match connect_tcp() {
            Ok(s) => s,
            Err(_) => {
                let _ = app.emit("uchat-event", json!({"kind": "status", "connected": false}));
                std::thread::sleep(Duration::from_secs(3));
                continue;
            }
        };
        let _ = stream.set_read_timeout(Some(Duration::from_secs(12)));
        let _ = stream.set_write_timeout(Some(Duration::from_secs(8)));
        let _ = stream.write_all(&connect_packet());
        let _ = stream.flush();
        // Ждём CONNACK: первый байт 0x20, затем remaining length, затем переменный заголовок.
        let mut hdr = [0u8; 1];
        if stream.read_exact(&mut hdr).is_err() || hdr[0] != 0x20 {
            let _ = app.emit("uchat-event", json!({"kind": "status", "connected": false}));
            std::thread::sleep(Duration::from_secs(3));
            continue;
        }
        let rl = match read_remaining(&mut stream) {
            Ok(n) => n,
            Err(_) => continue,
        };
        let mut skip = vec![0u8; rl];
        if stream.read_exact(&mut skip).is_err() {
            continue;
        }
        let topics = [
            "larpx/uchat/msg/#",
            "larpx/uchat/meta",
            "larpx/uchat/presence/#",
            "larpx/uchat/typing/#",
            "larpx/stats/u/#",
        ];
        if stream.write_all(&subscribe_packet(&topics)).is_err() {
            continue;
        }
        let _ = stream.flush();
        let writer_clone = match stream.try_clone() {
            Ok(s) => s,
            Err(_) => continue,
        };
        if let Ok(mut g) = WRITER.lock() {
            *g = Some(writer_clone);
        }
        let _ = app.emit("uchat-event", json!({"kind": "status", "connected": true}));

        loop {
            let mut first = [0u8; 1];
            match stream.read_exact(&mut first) {
                Ok(()) => {}
                Err(e) if e.kind() == std::io::ErrorKind::WouldBlock || e.kind() == std::io::ErrorKind::TimedOut => {
                    if let Ok(mut g) = WRITER.lock() {
                        if let Some(w) = g.as_mut() {
                            let _ = w.write_all(&[0xC0, 0x00]);
                            let _ = w.flush();
                        }
                    }
                    continue;
                }
                Err(_) => break,
            }
            let rl = match read_remaining(&mut stream) {
                Ok(n) if n <= 500_000 => n,
                _ => break,
            };
            let mut body = vec![0u8; rl];
            if stream.read_exact(&mut body).is_err() {
                break;
            }
            let ptype = first[0] >> 4;
            if ptype == 3 && body.len() >= 2 {
                // PUBLISH (QoS 0): topic length + topic + payload
                let tlen = ((body[0] as usize) << 8) | body[1] as usize;
                if tlen + 2 <= body.len() {
                    let topic = String::from_utf8_lossy(&body[2..2 + tlen]).to_string();
                    let payload = String::from_utf8_lossy(&body[2 + tlen..]).to_string();
                    if let Some((kind, id)) = topic_kind(&topic) {
                        let _ = app.emit(
                            "uchat-event",
                            json!({"kind": kind, "topic": topic, "id": id, "payload": payload, "retained": (first[0] & 0x01) == 0x01}),
                        );
                    }
                }
            }
        }
        if let Ok(mut g) = WRITER.lock() {
            *g = None;
        }
        let _ = app.emit("uchat-event", json!({"kind": "status", "connected": false}));
        std::thread::sleep(Duration::from_secs(2));
    });
    json!({"ok": true})
}

/// Публикация в разрешённый топик `larpx/...`.
#[tauri::command]
pub fn mqtt_publish(topic: String, payload: String, retain: bool) -> Value {
    let ok_topic = topic.starts_with(PREFIX)
        && topic.len() <= 220
        && !topic.contains('#')
        && !topic.contains('+')
        && !topic.chars().any(|c| c == '\0' || c.is_whitespace());
    if !ok_topic {
        return json!({"ok": false, "error": "bad topic"});
    }
    if payload.len() > 200_000 {
        return json!({"ok": false, "error": "too large"});
    }
    if let Ok(mut g) = WRITER.lock() {
        if let Some(w) = g.as_mut() {
            return match publish_raw(w, &topic, payload.as_bytes(), retain) {
                Ok(()) => json!({"ok": true}),
                Err(e) => json!({"ok": false, "error": e.to_string()}),
            };
        }
    }
    json!({"ok": false, "error": "not connected"})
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
    fn topic_routing() {
        assert_eq!(topic_kind("larpx/uchat/msg/m1"), Some(("msg", "m1".to_string())));
        assert_eq!(topic_kind("larpx/uchat/meta"), Some(("meta", String::new())));
        assert_eq!(topic_kind("larpx/uchat/presence/u1"), Some(("presence", "u1".to_string())));
        assert_eq!(topic_kind("larpx/stats/u/u1"), Some(("user", "u1".to_string())));
        assert_eq!(topic_kind("other/topic"), None);
    }
}

#[cfg(test)]
mod live_tests {
    use super::*;

    #[test]
    #[ignore]
    fn live_broker_handshake_and_pubsub() {
        let mut s = connect_tcp().expect("connect broker");
        s.set_read_timeout(Some(Duration::from_secs(10))).unwrap();
        s.write_all(&connect_packet()).unwrap();
        s.flush().unwrap();
        let mut b0 = [0u8; 1];
        s.read_exact(&mut b0).unwrap();
        assert_eq!(b0[0], 0x20, "CONNACK expected");
        let rl = read_remaining(&mut s).unwrap();
        let mut skip = vec![0u8; rl];
        s.read_exact(&mut skip).unwrap();
        let topic = format!("larpx/test/rust-{}", std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH).unwrap().as_millis());
        s.write_all(&subscribe_packet(&[&topic])).unwrap();
        s.flush().unwrap();
        publish_raw(&mut s, &topic, b"hello-rust", false).unwrap();
        let deadline = std::time::Instant::now() + Duration::from_secs(8);
        while std::time::Instant::now() < deadline {
            let mut first = [0u8; 1];
            if s.read_exact(&mut first).is_err() { break; }
            let rl = match read_remaining(&mut s) { Ok(n) => n, Err(_) => break };
            let mut body = vec![0u8; rl];
            if s.read_exact(&mut body).is_err() { break; }
            if first[0] >> 4 == 3 && body.len() >= 2 {
                let tl = ((body[0] as usize) << 8) | body[1] as usize;
                let tp = String::from_utf8_lossy(&body[2..2 + tl]).to_string();
                let pl = String::from_utf8_lossy(&body[2 + tl..]).to_string();
                if tp == topic && pl == "hello-rust" { return; }
            }
        }
        panic!("did not receive published message from broker");
    }
}