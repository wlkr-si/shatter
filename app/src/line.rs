use super::*;
use std::cell::Cell;
use std::io::{BufRead, BufReader, Read, Write};
use std::os::unix::net::UnixStream;
use std::path::{Path, PathBuf};
use std::sync::{Mutex, OnceLock, Weak};
use std::time::{Duration, Instant};

static HOME: OnceLock<(PathBuf, bool)> = OnceLock::new();

thread_local! {
    static DEADLINE: Cell<Option<Instant>> = const { Cell::new(None) };
}

pub fn deadline() -> Option<Instant> {
    DEADLINE.get()
}

pub fn with_deadline<T>(until: Option<Instant>, work: impl FnOnce() -> T) -> T {
    let previous = DEADLINE.replace(until);
    let reply = work();
    DEADLINE.set(previous);
    reply
}

fn separate(path: &Path) -> bool {
    path.is_absolute() && path.parent().is_some() && !path.iter().any(|name| name.eq_ignore_ascii_case(".shatter"))
}

fn plain(path: &Path) -> bool {
    match path.symlink_metadata() {
        Ok(item) => !item.is_symlink(),
        Err(error) => error.kind() == std::io::ErrorKind::NotFound,
    }
}

fn safe_home(root: &Path) -> bool {
    separate(root) && root.canonicalize().is_ok_and(|base| base == root)
        && ["run", "run/shatter.sock", "run/window.sock"].iter().all(|name| plain(&root.join(name)))
}

pub fn init_home(args: &mut [String]) -> Option<()> {
    let installed = "/Applications/Shatter.app/Contents/Helpers/Shatter Window.app/Contents/MacOS/ShatterWindow";
    let installed = std::env::current_exe().and_then(std::fs::canonicalize).is_ok_and(|exe| exe == Path::new(installed));
    let supplied = std::env::var_os("SHATTER_HOME").filter(|s| !s.is_empty()).map(PathBuf::from);
    let root = if installed {
        supplied.or_else(|| std::env::var_os("HOME").map(|h| PathBuf::from(h).join(".shatter")))?
    } else {
        let supplied = supplied.filter(|p| separate(p))?;
        let root = supplied.canonicalize().ok()?;
        if !safe_home(&root) { return None }
        let run = root.join("run");
        for i in 0..args.len() {
            let (value, inline) = if args[i] == "--inspect-socket" {
                (args.get(i + 1)?.as_str(), false)
            } else if let Some(value) = args[i].strip_prefix("--inspect-socket=") {
                (value, true)
            } else {
                continue;
            };
            let socket = Path::new(value);
            let parent = socket.parent()?.canonicalize().ok()?;
            let socket = parent.join(socket.file_name()?);
            if parent != run || !plain(&socket) { return None }
            if inline {
                args[i] = format!("--inspect-socket={}", socket.to_str()?);
            } else {
                args[i + 1] = socket.to_str()?.to_owned();
            }
        }
        root
    };
    HOME.set((root, installed)).ok()
}

pub fn home() -> &'static Path {
    &HOME.get().expect("Shatter home is set").0
}

pub fn development() -> bool {
    let (_, installed) = HOME.get().expect("Shatter home is set");
    !installed || std::env::var_os("SHATTER_DEV").is_some_and(|flag| flag == "1")
}

pub fn editor_target() -> Option<String> {
    let path = home().join("run/window-editor");
    let info = path.symlink_metadata().ok()?;
    if !info.is_file() || !(20..=32).contains(&info.len()) || std::env::args_os().any(|arg| arg == "--shatter-snapshot") {
        return None;
    }
    let lock = std::fs::File::open(home().join("run/window.lock")).ok()?;
    if !matches!(lock.try_lock(), Err(std::fs::TryLockError::WouldBlock)) {
        return None;
    }
    let mut id = String::new();
    std::fs::File::open(path).ok()?.take(32).read_to_string(&mut id).ok()?;
    Some(id)
}

pub fn connect(name: &str) -> std::io::Result<UnixStream> {
    let (home, installed) = HOME.get().expect("Shatter home is set");
    let refused = || std::io::Error::from(std::io::ErrorKind::PermissionDenied);
    if !installed && !safe_home(home) { return Err(refused()) }
    let path = home.join("run").join(name);
    let socket = UnixStream::connect(&path)?;
    if !installed {
        let address = socket.peer_addr()?;
        let bound = address.as_pathname().filter(|p| separate(p)).ok_or_else(refused)?;
        let staged = name == "shatter.sock" && bound.file_name().is_some_and(|n| n == "s")
            && bound.parent().is_some_and(|p| {
                p.parent() == path.parent() && p.file_name().is_some_and(|n| n.as_encoded_bytes().starts_with(b".bs"))
            });
        if !staged && bound != path && !bound.canonicalize().is_ok_and(|p| p == path) { return Err(refused()) }
    }
    Ok(socket)
}

pub fn ask(request: Value) -> Reply<Value> {
    response(request).and_then(checked)
}

pub fn response(request: Value) -> Reply<Value> {
    response_while(request, None)
}

#[derive(Default)]
pub struct Pending(Mutex<Option<UnixStream>>);

impl Drop for Pending {
    fn drop(&mut self) {
        if let Ok(Some(socket)) = self.0.get_mut() {
            let _ = socket.shutdown(std::net::Shutdown::Both);
        }
    }
}

pub fn response_while(mut request: Value, pending: Option<&Weak<Pending>>) -> Reply<Value> {
    if request["ask"] == "clipboard.write" {
        if let Some(board) = tools::offscreen_board() {
            if request["pasteboard"].is_null() {
                request["pasteboard"] = json!(board);
            }
        } else {
            request["sound"] = json!(true);
        }
    }
    let timeout = Duration::from_secs(match field(&request, "ask") {
        "render" | "video.edit" | "video.frame" | "clipboard.write" | "clipboard.drag" | "history.join" => 150,
        "text.view" | "text.read" => 60,
        _ => 12,
    });
    let timeout = deadline().map_or(timeout, |until| timeout.min(until.saturating_duration_since(Instant::now())));
    if timeout.is_zero() {
        return Err("Shatter did not answer.".into());
    }
    let socket = connect("shatter.sock").map_err(|error| {
        if error.kind() == std::io::ErrorKind::PermissionDenied {
            "Use a separate Shatter home for this build.".to_owned()
        } else {
            "Shatter is not running. Open it and try again.".to_owned()
        }
    })?;
    if let Some(token) = pending {
        let interrupted = || "The preview was canceled.".to_owned();
        let task = token.upgrade().ok_or_else(interrupted)?;
        *task.0.lock().map_err(|_| interrupted())? = Some(socket.try_clone().map_err(|_| interrupted())?);
    }
    exchange(socket, request, timeout)
}

pub fn ask_on(socket: UnixStream, request: Value, timeout: Duration) -> Reply<Value> {
    exchange(socket, request, timeout).and_then(checked)
}

fn exchange(mut socket: UnixStream, request: Value, timeout: Duration) -> Reply<Value> {
    if rune::is_headless() && request["front"] == true {
        return Err("This action needs a desktop window.".into());
    }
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
    let result = std::process::Command::new(app.join("MacOS/Shatter"))
        .args(args)
        .arg("--json")
        .env("SHATTER_HOME", home())
        .output()
        .map_err(|_| "Cannot run the Shatter command.")?;
    decode(&result.stdout).and_then(checked)
}

fn decode(bytes: &[u8]) -> Reply<Value> {
    serde_json::from_slice(bytes).map_err(|_| "Unreadable reply from Shatter.".to_owned())
}

pub fn checked(value: Value) -> Reply<Value> {
    if let Some(why) = value["error"].as_str() {
        return Err(why.to_owned());
    }
    Ok(value)
}

pub fn field<'a>(v: &'a Value, key: &str) -> &'a str {
    v[key].as_str().unwrap_or_default()
}
pub fn items<'a>(v: &'a Value, key: &str) -> &'a [Value] {
    v[key].as_array().or_else(|| v.as_array()).map_or(&[], Vec::as_slice)
}

pub fn strings<'a>(v: &'a Value, key: &str) -> impl Iterator<Item = &'a str> {
    items(v, key).iter().filter_map(Value::as_str)
}

pub fn rows(v: &Value, key: &str) -> Vec<Value> {
    items(v, key).to_vec()
}

pub fn temporary(ext: &str) -> PathBuf {
    let stamp = std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH).unwrap_or_default().as_nanos();
    home().join(format!("run/outbox/transfer-window-{}-{stamp}.{ext}", std::process::id()))
}
