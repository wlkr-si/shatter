use super::*;
use std::io::{BufRead, BufReader, Read, Write};
use std::os::unix::net::UnixStream;
use std::path::PathBuf;
use std::time::Duration;

pub fn isolated_home() -> bool {
    let installed = "/Applications/Shatter.app/Contents/Helpers/Shatter Window.app/Contents/MacOS/ShatterWindow";
    if std::env::current_exe().and_then(std::fs::canonicalize).is_ok_and(|exe| exe == std::path::Path::new(installed)) {
        return true;
    }
    let Some(root) = std::env::var_os("SHATTER_HOME").map(PathBuf::from) else { return false };
    let reserved = |path: &std::path::Path| path.iter().any(|name| name.eq_ignore_ascii_case(".shatter"));
    if !root.is_absolute() || reserved(&root) {
        return false;
    }
    let Ok(base) = root.canonicalize() else { return false };
    if base.parent().is_none() || reserved(&base) {
        return false;
    }
    ["run", "run/shatter.sock", "run/window.sock"].iter().all(|name| match base.join(name).symlink_metadata() {
        Ok(item) => !item.is_symlink(),
        Err(error) => error.kind() == std::io::ErrorKind::NotFound,
    })
}

pub fn home() -> PathBuf {
    std::env::var_os("SHATTER_HOME").map(PathBuf::from).unwrap_or_else(|| PathBuf::from(std::env::var_os("HOME").expect("HOME")).join(".shatter"))
}

pub fn ask(mut request: Value) -> Reply<Value> {
    if request["ask"] == "clipboard.write" && !rune::is_headless() {
        request["sound"] = json!(true);
    }
    let socket = UnixStream::connect(home().join("run/shatter.sock")).map_err(|_| "Shatter is not running. Open it and try again.".to_owned())?;
    let timeout = Duration::from_secs(match field(&request, "ask") {
        "render" | "video.edit" => 150,
        "text.view" | "text.read" => 60,
        _ => 12,
    });
    ask_on(socket, request, timeout)
}

pub fn ask_on(mut socket: UnixStream, request: Value, timeout: Duration) -> Reply<Value> {
    let timeout = Some(timeout);
    let failed = |_: std::io::Error| "Shatter did not answer.".to_owned();
    socket.set_read_timeout(timeout).map_err(failed)?;
    socket.set_write_timeout(timeout).map_err(failed)?;
    writeln!(socket, "{request}").map_err(failed)?;
    let mut line = String::new();
    BufReader::new(socket.take(32 * 1024 * 1024)).read_line(&mut line).map_err(failed)?;
    decode(line.as_bytes())
}

pub fn file_command(args: &[&str]) -> Reply<Value> {
    let exe = std::env::current_exe().map_err(|_| "Cannot locate the window.")?;
    let app = exe.ancestors().nth(5).ok_or("Cannot locate the application.")?;
    let result =
        std::process::Command::new(app.join("MacOS/Shatter")).args(args).arg("--json").output().map_err(|_| "Cannot run the Shatter command.")?;
    decode(&result.stdout)
}

fn decode(bytes: &[u8]) -> Reply<Value> {
    let value: Value = serde_json::from_slice(bytes).map_err(|_| "Unreadable reply from Shatter.")?;
    if let Some(why) = value["error"].as_str() {
        return Err(why.to_owned());
    }
    Ok(value)
}

pub fn field<'a>(v: &'a Value, key: &str) -> &'a str {
    v[key].as_str().unwrap_or_default()
}
pub fn rows(v: &Value, key: &str) -> Vec<Value> {
    v[key].as_array().or_else(|| v.as_array()).cloned().unwrap_or_default()
}

pub fn temporary(ext: &str) -> PathBuf {
    let stamp = std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH).unwrap_or_default().as_nanos();
    home().join(format!("run/outbox/transfer-window-{}-{stamp}.{ext}", std::process::id()))
}
