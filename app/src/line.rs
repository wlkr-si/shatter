use super::*;
use std::io::{BufRead, BufReader, Read, Write};
use std::os::unix::net::UnixStream;
use std::path::PathBuf;
use std::time::Duration;

pub fn home() -> PathBuf {
    std::env::var_os("SHATTER_HOME").map(PathBuf::from).unwrap_or_else(|| PathBuf::from(std::env::var_os("HOME").expect("HOME")).join(".shatter"))
}

pub fn ask(request: Value) -> Reply<Value> {
    let mut socket =
        UnixStream::connect(home().join("run/shatter.sock")).map_err(|_| "Shatter is offline. Start the resident and refresh.".to_owned())?;
    let timeout = Some(Duration::from_secs(12));
    let failed = |_: std::io::Error| "Shatter did not answer.".to_owned();
    socket.set_read_timeout(timeout).map_err(failed)?;
    socket.set_write_timeout(timeout).map_err(failed)?;
    writeln!(socket, "{request}").map_err(failed)?;
    let mut line = String::new();
    BufReader::new(socket.take(32 * 1024 * 1024)).read_line(&mut line).map_err(failed)?;
    let value: Value = serde_json::from_str(&line).map_err(|_| "Unreadable reply from Shatter.")?;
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
