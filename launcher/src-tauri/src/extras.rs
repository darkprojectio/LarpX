use std::collections::BTreeMap;
use std::fs;
use std::path::PathBuf;

use serde_json::{json, Value};

use crate::state::{AppState, APP_VERSION};
use crate::util;

fn tools_dir(state: &AppState) -> PathBuf {
    let beside_exe = state.base.join("tools");
    if beside_exe.is_dir() {
        return beside_exe;
    }
    let cwd = std::env::current_dir().unwrap_or_default().join("tools");
    if cwd.is_dir() {
        return cwd;
    }
    beside_exe
}

fn bin_path(state: &AppState, name: &str) -> PathBuf {
    tools_dir(state).join("bin").join(name)
}

fn python_command() -> Option<(&'static str, &'static [&'static str])> {
    for (program, args) in [("python", &["--version"][..]), ("py", &["--version"][..])] {
        if let Ok(out) = util::run(program, args) {
            // Windows Store alias for Python may exist but exit with an error and a hint in stderr.
            if out.status.success() {
                return Some((program, &[]));
            }
        }
    }
    None
}

fn run_python(state: &AppState) -> Result<Value, String> {
    let script = tools_dir(state).join("python").join("larpx_doctor.py");
    if !script.exists() {
        return Err(format!("python helper not found: {}", script.display()));
    }
    let (program, _) = python_command().ok_or_else(|| "Python runtime not found (python/py)".to_string())?;
    let output = util::run_s(program, &[script.to_string_lossy().to_string()], None)
        .map_err(|e| format!("failed to start Python: {e}"))?;
    parse_output("python", &output)
}

fn run_binary(state: &AppState, component: &str, file: &str) -> Result<Value, String> {
    let path = bin_path(state, file);
    if !path.exists() {
        return Err(format!("helper not found: {}", path.display()));
    }
    let output = util::run_s(&path.to_string_lossy(), &[], None)
        .map_err(|e| format!("failed to start {component}: {e}"))?;
    parse_output(component, &output)
}

fn parse_output(component: &str, output: &std::process::Output) -> Result<Value, String> {
    let stdout = String::from_utf8_lossy(&output.stdout).trim().to_string();
    let stderr = String::from_utf8_lossy(&output.stderr).trim().to_string();
    if !output.status.success() && stdout.is_empty() {
        return Err(format!("{component} exited with {}: {stderr}", output.status));
    }
    let parsed: Value = serde_json::from_str(&stdout).unwrap_or_else(|_| json!({ "raw": stdout }));
    Ok(json!({
        "ok": output.status.success(),
        "component": component,
        "exit_code": output.status.code(),
        "result": parsed,
        "stderr": stderr
    }))
}

fn plugin_dirs(state: &AppState) -> Vec<PathBuf> {
    let mut dirs = Vec::new();
    let data_plugins = state.data.join("plugins");
    if data_plugins.is_dir() {
        dirs.push(data_plugins);
    }
    let bundled = tools_dir(state).join("lua").join("plugins");
    if bundled.is_dir() && !dirs.contains(&bundled) {
        dirs.push(bundled);
    }
    dirs
}

fn list_plugins(state: &AppState) -> Vec<Value> {
    let mut out = Vec::new();
    for dir in plugin_dirs(state) {
        if let Ok(rd) = fs::read_dir(&dir) {
            for entry in rd.flatten() {
                let path = entry.path();
                if path.extension().and_then(|e| e.to_str()).map(|e| e.eq_ignore_ascii_case("lua")) != Some(true) {
                    continue;
                }
                let name = path.file_stem().and_then(|s| s.to_str()).unwrap_or("plugin").to_string();
                if out.iter().any(|v: &Value| v.get("name").and_then(|n| n.as_str()) == Some(name.as_str())) {
                    continue;
                }
                out.push(json!({
                    "name": name,
                    "file": path.to_string_lossy(),
                    "size": fs::metadata(&path).map(|m| m.len()).unwrap_or(0)
                }));
            }
        }
    }
    out.sort_by(|a, b| a["name"].as_str().unwrap_or("").cmp(b["name"].as_str().unwrap_or("")));
    out
}

fn lua_to_json(value: mlua::Value) -> Value {
    match value {
        mlua::Value::Nil => Value::Null,
        mlua::Value::Boolean(b) => Value::Bool(b),
        mlua::Value::Integer(i) => json!(i),
        mlua::Value::Number(n) => json!(n),
        mlua::Value::String(s) => Value::String(s.to_string_lossy().to_string()),
        mlua::Value::Table(t) => {
            let mut entries: Vec<(String, Value, Option<i64>)> = Vec::new();
            for pair in t.pairs::<mlua::Value, mlua::Value>() {
                if let Ok((k, v)) = pair {
                    match &k {
                        mlua::Value::Integer(i) => entries.push((i.to_string(), lua_to_json(v), Some(*i))),
                        mlua::Value::String(s) => entries.push((s.to_string_lossy().to_string(), lua_to_json(v), None)),
                        mlua::Value::Boolean(b) => entries.push((b.to_string(), lua_to_json(v), None)),
                        _ => entries.push(("value".to_string(), lua_to_json(v), None)),
                    }
                }
            }
            let int_entries: Option<BTreeMap<i64, Value>> = entries
                .iter()
                .map(|(_, v, idx)| idx.map(|i| (i, v.clone())))
                .collect();
            if let Some(map) = int_entries {
                let is_sequence = !map.is_empty() && map.keys().enumerate().all(|(i, k)| *k == (i as i64) + 1);
                if is_sequence {
                    return Value::Array(map.into_values().collect());
                }
            }
            let mut obj = serde_json::Map::new();
            for (key, value, _) in entries {
                obj.insert(key, value);
            }
            Value::Object(obj)
        }
        _ => json!(format!("{value:?}")),
    }
}

#[tauri::command]
pub fn extra_status(state: tauri::State<'_, AppState>) -> Value {
    let tools = tools_dir(&state);
    let python_ready = python_command().is_some();
    let python_script = tools.join("python").join("larpx_doctor.py").exists();
    let plugins = list_plugins(&state);
    let components = vec![
        json!({
            "id": "cpp", "name": "C++ native probe", "language": "C++ (MSVC, Win32)",
            "available": bin_path(&state, "larpx-probe-cpp.exe").exists(),
            "purpose": "Low-level Windows memory/CPU probe",
            "path": bin_path(&state, "larpx-probe-cpp.exe").to_string_lossy()
        }),
        json!({
            "id": "csharp", "name": "C# probe", "language": "C# (.NET Framework)",
            "available": bin_path(&state, "larpx-probe-cs.exe").exists(),
            "purpose": "Managed runtime and process metrics",
            "path": bin_path(&state, "larpx-probe-cs.exe").to_string_lossy()
        }),
        json!({
            "id": "go", "name": "Go probe", "language": "Go",
            "available": bin_path(&state, "larpx-probe-go.exe").exists(),
            "purpose": "Single-binary helper + SHA-256 integrity probe",
            "path": bin_path(&state, "larpx-probe-go.exe").to_string_lossy()
        }),
        json!({
            "id": "python", "name": "Python doctor", "language": "Python",
            "available": python_ready && python_script,
            "purpose": "Runtime and system-drive diagnostics",
            "path": tools.join("python").join("larpx_doctor.py").to_string_lossy()
        }),
        json!({
            "id": "lua", "name": "Lua plugin host", "language": "Lua 5.4 (mlua, vendored)",
            "available": true,
            "purpose": "Sandbox-friendly plugins from data/plugins/*.lua",
            "plugins": plugins.len()
        })
    ];
    json!({
        "ok": true,
        "version": APP_VERSION,
        "tools_dir": tools.to_string_lossy(),
        "components": components,
        "plugins": plugins
    })
}

#[tauri::command]
pub fn extra_run(state: tauri::State<'_, AppState>, component: String) -> Result<Value, String> {
    match component.as_str() {
        "cpp" => run_binary(&state, "cpp", "larpx-probe-cpp.exe"),
        "csharp" => run_binary(&state, "csharp", "larpx-probe-cs.exe"),
        "go" => run_binary(&state, "go", "larpx-probe-go.exe"),
        "python" => run_python(&state),
        "lua" => {
            let plugins = list_plugins(&state);
            let first = plugins
                .first()
                .and_then(|p| p.get("name"))
                .and_then(|n| n.as_str())
                .ok_or_else(|| "No Lua plugins found. Add .lua files to data/plugins".to_string())?
                .to_string();
            extra_run_plugin(state, first)
        }
        other => Err(format!("unknown extra component: {other}")),
    }
}

#[tauri::command]
pub fn extra_plugins(state: tauri::State<'_, AppState>) -> Value {
    json!({ "ok": true, "plugins": list_plugins(&state) })
}

#[tauri::command]
pub fn extra_run_plugin(state: tauri::State<'_, AppState>, name: String) -> Result<Value, String> {
    if name.is_empty() || name.chars().any(|c| !(c.is_ascii_alphanumeric() || c == '_' || c == '-')) {
        return Err("invalid plugin name".to_string());
    }
    let mut file: Option<PathBuf> = None;
    for dir in plugin_dirs(&state) {
        let candidate = dir.join(format!("{name}.lua"));
        if candidate.is_file() {
            file = Some(candidate);
            break;
        }
    }
    let path = file.ok_or_else(|| format!("Lua plugin not found: {name}"))?;
    let code = fs::read_to_string(&path).map_err(|e| e.to_string())?;
    let lua = mlua::Lua::new();
    lua.globals().set("larpx_version", APP_VERSION).map_err(|e| e.to_string())?;
    let mut value: mlua::Value = lua.load(&code).set_name(&name).eval().map_err(|e| e.to_string())?;
    if matches!(value, mlua::Value::Nil) {
        let run_fn: mlua::Function = lua.globals().get("run").map_err(|e| e.to_string())?;
        value = run_fn.call(()).map_err(|e| e.to_string())?;
    }
    Ok(json!({
        "ok": true,
        "component": "lua",
        "plugin": name,
        "file": path.to_string_lossy(),
        "result": lua_to_json(value)
    }))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn lua_value_conversion_builds_objects_and_arrays() {
        let lua = mlua::Lua::new();
        let value: mlua::Value = lua.load("return { a = 1, b = 'two', c = true, d = { 1, 2, 3 } }").eval().unwrap();
        let json = lua_to_json(value);
        assert_eq!(json["a"], 1);
        assert_eq!(json["b"], "two");
        assert_eq!(json["c"], true);
        assert_eq!(json["d"][0], 1);
        assert_eq!(json["d"][1], 2);
        assert_eq!(json["d"][2], 3);
    }
}
