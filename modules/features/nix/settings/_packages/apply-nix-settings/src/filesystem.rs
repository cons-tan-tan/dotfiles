use std::fs::{self, File, OpenOptions};
use std::io::{self, Read, Write};
use std::os::unix::fs::{MetadataExt, OpenOptionsExt, PermissionsExt};
use std::path::{Path, PathBuf};

use crate::error::{AppError, Result};

#[derive(Default, Eq, PartialEq)]
struct Snapshot {
    bytes: Vec<u8>,
    mode: Option<u32>,
}

pub struct TargetLock {
    target: PathBuf,
    directory: PathBuf,
    current: Snapshot,
    _lock: File,
}

impl TargetLock {
    pub fn acquire(target: &Path) -> Result<Self> {
        let parent = parent_or_current(target);
        let existed = parent.exists();
        fs::create_dir_all(parent)
            .map_err(|error| AppError::io("create directory", parent, error))?;
        if !existed {
            fs::set_permissions(parent, fs::Permissions::from_mode(0o755))
                .map_err(|error| AppError::io("set directory mode on", parent, error))?;
        }
        let directory = parent
            .canonicalize()
            .map_err(|error| AppError::io("canonicalize", parent, error))?;
        let name = target.file_name().ok_or_else(|| {
            AppError::new(format!(
                "apply-nix-settings: target has no file name: {}",
                target.display()
            ))
        })?;
        let target = directory.join(name);
        validate_target(&target)?;

        let lock_path = directory.join(".apply-nix-settings.lock");
        if let Ok(metadata) = fs::symlink_metadata(&lock_path)
            && !metadata.is_file()
        {
            return Err(AppError::new(format!(
                "apply-nix-settings: lock path is not a regular file: {}",
                lock_path.display()
            )));
        }
        let lock = OpenOptions::new()
            .read(true)
            .write(true)
            .create(true)
            .truncate(false)
            .mode(0o600)
            .custom_flags(libc::O_NOFOLLOW)
            .open(&lock_path)
            .map_err(|error| AppError::io("open lock file", &lock_path, error))?;
        lock.set_permissions(fs::Permissions::from_mode(0o600))
            .map_err(|error| AppError::io("set lock mode on", &lock_path, error))?;
        lock.lock()
            .map_err(|error| AppError::io("lock", &lock_path, error))?;
        let current = read_snapshot(&target)?;

        Ok(Self {
            target,
            directory,
            current,
            _lock: lock,
        })
    }

    pub fn target(&self) -> &Path {
        &self.target
    }

    pub fn current(&self) -> &[u8] {
        &self.current.bytes
    }

    pub fn replace(&self, content: &[u8]) -> Result<()> {
        atomic_replace_with_hook(self, content, |_| Ok(()))
    }

    fn conflict(&self) -> AppError {
        AppError::new(format!(
            "apply-nix-settings: target changed during update: {}",
            self.target.display()
        ))
    }
}

pub(crate) fn parent_or_current(path: &Path) -> &Path {
    path.parent()
        .filter(|parent| !parent.as_os_str().is_empty())
        .unwrap_or_else(|| Path::new("."))
}

pub fn read_target(path: &Path) -> Result<Vec<u8>> {
    Ok(read_snapshot(path)?.bytes)
}

fn validate_target(path: &Path) -> Result<()> {
    match fs::symlink_metadata(path) {
        Ok(metadata) => validate_target_type(path, &metadata),
        Err(error) if error.kind() == io::ErrorKind::NotFound => Ok(()),
        Err(error) => Err(AppError::io("inspect target", path, error)),
    }
}

fn validate_target_type(path: &Path, metadata: &fs::Metadata) -> Result<()> {
    if metadata.file_type().is_symlink() {
        return Err(AppError::new(format!(
            "apply-nix-settings: target must not be a symlink: {}",
            path.display()
        )));
    }
    if !metadata.is_file() {
        return Err(AppError::new(format!(
            "apply-nix-settings: target is not a regular file: {}",
            path.display()
        )));
    }
    Ok(())
}

fn read_snapshot(path: &Path) -> Result<Snapshot> {
    validate_target(path)?;
    let mut file = match OpenOptions::new()
        .read(true)
        .custom_flags(libc::O_NOFOLLOW | libc::O_NONBLOCK)
        .open(path)
    {
        Ok(file) => file,
        Err(error) if error.kind() == io::ErrorKind::NotFound => return Ok(Snapshot::default()),
        Err(error) => return Err(AppError::io("read target", path, error)),
    };
    let metadata = file
        .metadata()
        .map_err(|error| AppError::io("inspect target", path, error))?;
    validate_target_type(path, &metadata)?;
    let mut bytes = Vec::new();
    file.read_to_end(&mut bytes)
        .map_err(|error| AppError::io("read target", path, error))?;
    Ok(Snapshot {
        bytes,
        mode: Some(metadata.mode() & 0o7777),
    })
}

pub fn read_snippet(path: &Path) -> Result<Vec<u8>> {
    let metadata = fs::metadata(path).map_err(|error| {
        AppError::new(format!(
            "apply-nix-settings: snippet not found: {}: {error}",
            path.display()
        ))
    })?;
    if !metadata.is_file() {
        return Err(AppError::new(format!(
            "apply-nix-settings: snippet is not a regular file: {}",
            path.display()
        )));
    }
    fs::read(path).map_err(|error| AppError::io("read snippet", path, error))
}

#[derive(Clone, Copy, Debug, Eq, PartialEq)]
enum AtomicStage {
    Write,
    Sync,
    Rename,
}

fn atomic_replace_with_hook(
    lock: &TargetLock,
    content: &[u8],
    mut hook: impl FnMut(AtomicStage) -> io::Result<()>,
) -> Result<()> {
    let target = lock.target();
    let directory = &lock.directory;
    let mut temporary = tempfile::Builder::new()
        .prefix(".apply-nix-settings.tmp.")
        .tempfile_in(directory)
        .map_err(|error| AppError::io("create temporary file in", directory, error))?;
    temporary
        .as_file()
        .set_permissions(fs::Permissions::from_mode(0o600))
        .map_err(|error| AppError::io("set temporary mode in", directory, error))?;
    hook(AtomicStage::Write)
        .map_err(|error| AppError::io("write temporary file for", target, error))?;
    temporary
        .write_all(content)
        .map_err(|error| AppError::io("write temporary file for", target, error))?;
    hook(AtomicStage::Sync)
        .map_err(|error| AppError::io("sync temporary file for", target, error))?;
    temporary
        .as_file()
        .sync_all()
        .map_err(|error| AppError::io("sync temporary file for", target, error))?;
    temporary
        .as_file()
        .set_permissions(fs::Permissions::from_mode(0o644))
        .map_err(|error| AppError::io("set target mode for", target, error))?;
    temporary
        .as_file()
        .sync_all()
        .map_err(|error| AppError::io("sync target mode for", target, error))?;
    hook(AtomicStage::Rename)
        .map_err(|error| AppError::io("rename temporary file for", target, error))?;
    if lock.current.mode.is_some() {
        // Other editors may not take our lock. Recheck as late as possible.
        if read_snapshot(target)? != lock.current {
            return Err(lock.conflict());
        }
        temporary.persist(target)
    } else {
        temporary.persist_noclobber(target)
    }
    .map_err(|error| match error.error.kind() {
        io::ErrorKind::AlreadyExists => lock.conflict(),
        _ => AppError::io("rename temporary file for", target, error.error),
    })?;
    sync_directory(directory)?;
    Ok(())
}

fn sync_directory(directory: &Path) -> Result<()> {
    let file = File::open(directory)
        .map_err(|error| AppError::io("open directory for sync", directory, error))?;
    match file.sync_all() {
        Ok(()) => Ok(()),
        Err(error)
            if matches!(
                error.kind(),
                io::ErrorKind::InvalidInput | io::ErrorKind::Unsupported
            ) =>
        {
            Ok(())
        }
        Err(error) => Err(AppError::io("sync directory", directory, error)),
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::os::unix::fs::symlink;
    use std::process::{Command, Stdio};
    use std::sync::{Arc, Barrier, mpsc};
    use std::thread;
    use std::time::{Duration, Instant};
    use tempfile::tempdir;

    use crate::managed_block;

    const LOCK_PATH_ENV: &str = "APPLY_NIX_SETTINGS_TEST_LOCK_PATH";
    const READY_PATH_ENV: &str = "APPLY_NIX_SETTINGS_TEST_READY_PATH";
    const RELEASE_PATH_ENV: &str = "APPLY_NIX_SETTINGS_TEST_RELEASE_PATH";

    fn wait_for_path(path: &Path) {
        let deadline = Instant::now() + Duration::from_secs(10);
        while !path.exists() {
            assert!(
                Instant::now() < deadline,
                "timed out waiting for {}",
                path.display()
            );
            thread::sleep(Duration::from_millis(10));
        }
    }

    #[test]
    fn child_process_holds_target_lock() {
        let Some(lock_path) = std::env::var_os(LOCK_PATH_ENV) else {
            return;
        };
        let ready_path = PathBuf::from(
            std::env::var_os(READY_PATH_ENV).expect("child process ready marker path"),
        );
        let release_path = PathBuf::from(
            std::env::var_os(RELEASE_PATH_ENV).expect("child process release marker path"),
        );
        let lock = OpenOptions::new()
            .create(true)
            .read(true)
            .write(true)
            .truncate(false)
            .open(lock_path)
            .expect("open target lock in child");
        lock.lock().expect("lock target in child");
        fs::write(&ready_path, b"ready").expect("publish child ready marker");
        wait_for_path(&release_path);
        lock.unlock().expect("unlock target in child");
    }

    #[test]
    fn a_bare_relative_path_uses_the_current_directory() {
        assert_eq!(
            parent_or_current(Path::new("nix.custom.conf")),
            Path::new(".")
        );
    }

    #[test]
    fn atomically_replaces_content_and_sets_mode() {
        let work = tempdir().unwrap();
        let target = work.path().join("nix.custom.conf");
        fs::write(&target, b"old").unwrap();
        fs::set_permissions(&target, fs::Permissions::from_mode(0o600)).unwrap();
        let lock = TargetLock::acquire(&target).unwrap();
        lock.replace(b"new").unwrap();
        assert_eq!(fs::read(&target).unwrap(), b"new");
        assert_eq!(fs::metadata(&target).unwrap().mode() & 0o777, 0o644);
    }

    #[test]
    fn creates_missing_target_directories_with_stable_permissions() {
        let work = tempdir().unwrap();
        let directory = work.path().join("new/nix");
        let target = directory.join("nix.custom.conf");

        let lock = TargetLock::acquire(&target).unwrap();
        lock.replace(b"new").unwrap();

        assert_eq!(fs::metadata(&directory).unwrap().mode() & 0o777, 0o755);
        assert_eq!(fs::metadata(&target).unwrap().mode() & 0o777, 0o644);
    }

    #[test]
    fn rejects_non_file_snippets_before_creating_a_target() {
        let work = tempdir().unwrap();
        let snippet = work.path().join("snippet");
        fs::create_dir(&snippet).unwrap();

        assert!(read_snippet(&snippet).is_err());
    }

    #[test]
    fn rejects_target_symlink_and_non_regular_file() {
        let work = tempdir().unwrap();
        let real = work.path().join("real");
        let link = work.path().join("link");
        fs::write(&real, b"keep").unwrap();
        symlink(&real, &link).unwrap();
        assert!(TargetLock::acquire(&link).is_err());
        assert_eq!(fs::read(&real).unwrap(), b"keep");

        let directory = work.path().join("directory");
        fs::create_dir(&directory).unwrap();
        assert!(TargetLock::acquire(&directory).is_err());
    }

    fn assert_no_temporary_files(directory: &Path) {
        assert!(fs::read_dir(directory).unwrap().all(|entry| {
            !entry
                .unwrap()
                .file_name()
                .to_string_lossy()
                .starts_with(".apply-nix-settings.tmp.")
        }));
    }

    #[test]
    fn injected_failures_preserve_target_and_remove_temporary_files() {
        for stage in [AtomicStage::Write, AtomicStage::Sync, AtomicStage::Rename] {
            let work = tempdir().unwrap();
            let target = work.path().join("nix.custom.conf");
            fs::write(&target, b"old").unwrap();
            fs::set_permissions(&target, fs::Permissions::from_mode(0o600)).unwrap();
            let lock = TargetLock::acquire(&target).unwrap();
            let result = atomic_replace_with_hook(&lock, b"new", |current| {
                if current == stage {
                    Err(io::Error::other("injected failure"))
                } else {
                    Ok(())
                }
            });
            assert!(result.is_err());
            assert_eq!(fs::read(&target).unwrap(), b"old");
            assert_eq!(fs::metadata(&target).unwrap().mode() & 0o777, 0o600);
            assert_no_temporary_files(work.path());
        }
    }

    #[test]
    fn concurrent_target_changes_abort_publication() {
        for (initial, external) in [
            (Some("original"), Some(("external", 0o600))),
            (Some(""), None),
            (None, Some(("", 0o600))),
            (Some("old"), Some(("old", 0o644))),
            #[cfg(target_os = "linux")]
            (Some("old"), Some(("old", 0o1600))),
        ] {
            let work = tempdir().unwrap();
            let target = work.path().join("nix.custom.conf");
            if let Some(value) = initial {
                fs::write(&target, value).unwrap();
                fs::set_permissions(&target, fs::Permissions::from_mode(0o600)).unwrap();
            }
            let lock = TargetLock::acquire(&target).unwrap();
            let error = atomic_replace_with_hook(&lock, b"new", |stage| {
                if stage != AtomicStage::Rename {
                    return Ok(());
                }
                if let Some((value, mode)) = external {
                    if initial != Some(value) {
                        fs::write(&target, value)?;
                    }
                    fs::set_permissions(&target, fs::Permissions::from_mode(mode))
                } else {
                    fs::remove_file(&target)
                }
            })
            .unwrap_err();

            assert_eq!(
                error.to_string(),
                format!(
                    "apply-nix-settings: target changed during update: {}",
                    lock.target().display()
                )
            );
            if let Some((value, mode)) = external {
                assert_eq!(fs::read_to_string(&target).unwrap(), value);
                assert_eq!(fs::metadata(&target).unwrap().mode() & 0o7777, mode);
            } else {
                assert!(!target.try_exists().unwrap());
            }
            assert_no_temporary_files(work.path());
        }
    }

    #[test]
    fn a_waiting_writer_reads_the_target_again_after_locking() {
        let work = tempdir().unwrap();
        let target = work.path().join("nix.custom.conf");
        fs::write(&target, b"old").unwrap();
        let lock_path = work.path().join(".apply-nix-settings.lock");
        let holder = OpenOptions::new()
            .read(true)
            .write(true)
            .create(true)
            .truncate(false)
            .open(&lock_path)
            .unwrap();
        holder.lock().unwrap();

        let waiting_target = target.clone();
        let waiting = thread::spawn(move || {
            let lock = TargetLock::acquire(&waiting_target).unwrap();
            assert_eq!(lock.current(), b"new");
        });
        thread::yield_now();
        fs::write(&target, b"new").unwrap();
        holder.unlock().unwrap();

        waiting.join().unwrap();
    }

    #[test]
    fn target_lock_blocks_while_another_process_holds_the_lock() {
        let work = tempdir().unwrap();
        let target = work.path().join("nix.custom.conf");
        fs::write(&target, b"old").unwrap();
        let lock_path = work.path().join(".apply-nix-settings.lock");
        let ready_path = work.path().join("lock-ready");
        let release_path = work.path().join("lock-release");
        let mut child = Command::new(std::env::current_exe().expect("current test executable"))
            .args([
                "--exact",
                "filesystem::tests::child_process_holds_target_lock",
                "--nocapture",
            ])
            .env(LOCK_PATH_ENV, &lock_path)
            .env(READY_PATH_ENV, &ready_path)
            .env(RELEASE_PATH_ENV, &release_path)
            .stdout(Stdio::null())
            .stderr(Stdio::null())
            .spawn()
            .expect("spawn lock holder");
        wait_for_path(&ready_path);

        let waiting_target = target.clone();
        let (sender, receiver) = mpsc::channel();
        let (started_sender, started_receiver) = mpsc::channel();
        let waiter = thread::spawn(move || {
            started_sender
                .send(())
                .expect("signal waiting thread start");
            sender
                .send(TargetLock::acquire(&waiting_target))
                .expect("send lock result");
        });
        started_receiver
            .recv_timeout(Duration::from_secs(10))
            .expect("waiting thread should start");
        let early_result = receiver.recv_timeout(Duration::from_millis(100));
        let blocked = matches!(early_result, Err(mpsc::RecvTimeoutError::Timeout));

        fs::write(&release_path, b"release").expect("release child lock holder");
        let acquire_result = match early_result {
            Ok(result) => result,
            Err(mpsc::RecvTimeoutError::Timeout) => receiver
                .recv_timeout(Duration::from_secs(10))
                .expect("lock acquisition should resume"),
            Err(mpsc::RecvTimeoutError::Disconnected) => {
                Err(AppError::new("waiting lock thread disconnected"))
            }
        };
        let waiter_result = waiter.join();
        let child_status = child.wait().expect("wait for lock holder");

        assert!(
            blocked,
            "target lock did not block behind the child process"
        );
        assert!(child_status.success());
        waiter_result.expect("join waiting thread");
        drop(acquire_result.expect("acquire target lock"));
    }

    #[test]
    fn concurrent_updates_never_mix_managed_blocks() {
        let work = tempdir().unwrap();
        let target = work.path().join("nix.custom.conf");
        fs::write(&target, b"before = keep\n").unwrap();
        let barrier = Arc::new(Barrier::new(3));
        let mut writers = Vec::new();
        for snippet in [b"writer = one\n".as_slice(), b"writer = two\n"] {
            let target = target.clone();
            let barrier = Arc::clone(&barrier);
            let snippet = snippet.to_vec();
            writers.push(thread::spawn(move || {
                barrier.wait();
                let lock = TargetLock::acquire(&target).unwrap();
                let desired = managed_block::render_desired(lock.current(), &snippet).unwrap();
                lock.replace(&desired).unwrap();
            }));
        }
        barrier.wait();
        for writer in writers {
            writer.join().unwrap();
        }

        let content = fs::read(&target).unwrap();
        assert_eq!(
            content
                .windows(managed_block::BEGIN_MARKER.len())
                .filter(|window| *window == managed_block::BEGIN_MARKER)
                .count(),
            1
        );
        assert!(
            content
                .windows(b"writer = one".len())
                .any(|window| window == b"writer = one")
                || content
                    .windows(b"writer = two".len())
                    .any(|window| window == b"writer = two")
        );
    }
}
