//! The Finder app can reconnect after a UI crash. A private socket identifies
//! the owning process even when the API was moved in Settings or uses port 0.
//! Neither a second launch nor a stale Quit may replace a running show.
use std::{
    fs::{self, File, OpenOptions},
    io::{self, BufRead, BufReader, Read, Write},
    net::SocketAddr,
    os::unix::{
        fs::{DirBuilderExt, FileTypeExt, OpenOptionsExt, PermissionsExt},
        io::AsRawFd,
        net::{UnixListener, UnixStream},
    },
    path::{Path, PathBuf},
    sync::{
        Arc, Mutex,
        atomic::{AtomicBool, Ordering},
    },
    time::Duration,
};

pub struct Desktop {
    path: PathBuf,
    _lock: File,
    endpoint: Arc<Mutex<Option<(u16, String)>>>,
}

impl Desktop {
    pub fn start(data: &Path, quit: Arc<AtomicBool>) -> io::Result<Self> {
        fs::DirBuilder::new()
            .recursive(true)
            .mode(0o700)
            .create(data)?;
        let lock = OpenOptions::new()
            .create(true)
            .append(true)
            .mode(0o600)
            .open(data.join("core.lock"))?;
        lock.try_lock()?;
        let path = data.join("core.sock");
        // Only the lock holder can remove a socket left by a dead process.
        if fs::symlink_metadata(&path).is_ok_and(|m| m.file_type().is_socket()) {
            fs::remove_file(&path)?;
        }
        let listener = UnixListener::bind(&path)?;
        fs::set_permissions(&path, fs::Permissions::from_mode(0o600))?;
        let desktop = Desktop {
            path,
            _lock: lock,
            endpoint: Default::default(),
        };
        let endpoint = desktop.endpoint.clone();
        std::thread::Builder::new()
            .name("desktop".into())
            .spawn(move || {
                crate::system::awaited_thread();
                for conn in listener.incoming() {
                    let Ok(socket) = conn else { break };
                    let _ = handle(socket, &endpoint, &quit);
                }
            })?;
        Ok(desktop)
    }

    pub fn publish(&self, addr: SocketAddr, session: &str) {
        *self.endpoint.lock().unwrap() = Some((addr.port(), session.to_owned()));
    }
}

impl Drop for Desktop {
    fn drop(&mut self) {
        let _ = fs::remove_file(&self.path);
    }
}

fn handle(
    mut socket: UnixStream,
    endpoint: &Mutex<Option<(u16, String)>>,
    quit: &AtomicBool,
) -> io::Result<()> {
    #[cfg(target_os = "macos")]
    {
        let (mut user, mut group) = (0, 0);
        // SAFETY: both output pointers are valid and socket owns the descriptor.
        if unsafe {
            libc::getpeereid(socket.as_raw_fd(), &mut user, &mut group) != 0
                || user != libc::geteuid()
        } {
            return Err(io::ErrorKind::PermissionDenied.into());
        }
    }
    let timeout = Some(Duration::from_secs(1));
    socket.set_read_timeout(timeout)?;
    socket.set_write_timeout(timeout)?;
    let mut command = String::new();
    BufReader::new((&socket).take(256)).read_line(&mut command)?;
    let Some((port, session)) = endpoint.lock().unwrap().clone() else {
        return writeln!(socket, "starting");
    };
    if quit.load(Ordering::Acquire) {
        return writeln!(socket, "stopping");
    }
    let mut parts = command.split_whitespace();
    match parts.next() {
        Some("endpoint") => writeln!(socket, "{port} {session}"),
        Some("stop") if parts.next() == Some(&session) => {
            quit.store(true, Ordering::Release);
            writeln!(socket, "stopping")
        }
        #[cfg(target_os = "macos")]
        Some("operator") if parts.next() == Some(&session) => {
            if let Some(id) = parts.next().and_then(|n| n.parse().ok()) {
                display::set_operator_screen(id);
            }
            writeln!(socket, "ok")
        }
        _ => writeln!(socket, "rejected"),
    }
}

/// A detached engine has no terminal. Keep a bounded log beside its flight recorder.
pub fn log(data: &Path) -> io::Result<()> {
    let dir = data.join("logs");
    fs::create_dir_all(&dir)?;
    let log = dir.join("core.log");
    if fs::metadata(&log).is_ok_and(|m| m.len() > 10 << 20) {
        fs::rename(&log, log.with_extension("old.log"))?;
    }
    let file = OpenOptions::new()
        .create(true)
        .append(true)
        .mode(0o600)
        .open(log)?;
    for fd in [libc::STDOUT_FILENO, libc::STDERR_FILENO] {
        // SAFETY: dup2 copies the open descriptor. Both copies outlive this File.
        if unsafe { libc::dup2(file.as_raw_fd(), fd) } == -1 {
            return Err(io::Error::last_os_error());
        }
    }
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn exclusive_owner_and_only_the_current_session_can_quit() {
        let dir = std::env::temp_dir().join(format!("mp-{}", std::process::id()));
        let quit = Arc::new(AtomicBool::new(false));
        let desktop = Desktop::start(&dir, quit.clone()).unwrap();
        let ask = |cmd: &str| {
            let mut socket = UnixStream::connect(dir.join("core.sock")).unwrap();
            writeln!(socket, "{cmd}").unwrap();
            BufReader::new(socket).lines().next().unwrap().unwrap()
        };
        assert_eq!(ask("endpoint"), "starting");
        assert_eq!(
            fs::metadata(dir.join("core.sock"))
                .unwrap()
                .permissions()
                .mode()
                & 0o777,
            0o600
        );
        assert!(Desktop::start(&dir, quit.clone()).is_err());
        desktop.publish("127.0.0.1:42718".parse().unwrap(), "first");
        assert_eq!(ask("endpoint"), "42718 first");
        desktop.publish("0.0.0.0:4799".parse().unwrap(), "next");
        assert_eq!(ask("endpoint"), "4799 next");
        assert_eq!(ask("stop first"), "rejected");
        assert!(!quit.load(Ordering::Acquire));
        assert_eq!(ask("stop next"), "stopping");
        assert!(quit.load(Ordering::Acquire));
        drop(desktop);
        assert!(!dir.join("core.sock").exists());
        fs::write(dir.join("core.sock"), b"not a socket").unwrap();
        assert!(Desktop::start(&dir, quit.clone()).is_err());
        assert_eq!(fs::read(dir.join("core.sock")).unwrap(), b"not a socket");
        fs::remove_dir_all(dir).unwrap();
    }
}
