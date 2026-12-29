use std::fs::{self, File, OpenOptions};
use std::io::{self, Read, Write};
use std::os::unix::fs::{MetadataExt, OpenOptionsExt, PermissionsExt};
use std::path::{Path, PathBuf};

use tempfile::Builder;

use crate::error::{AppError, Result};

pub const MAX_CONFIG_BYTES: u64 = 1024 * 1024;

#[derive(Eq, PartialEq)]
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
        ensure_directory(parent)?;
        let parent_metadata = fs::symlink_metadata(parent)
            .map_err(|error| AppError::io("reinspect directory", parent, error))?;
        if parent_metadata.file_type().is_symlink() || !parent_metadata.is_dir() {
            return Err(AppError::new(format!(
                "aws-config-helper: target parent is not a real directory: {}",
                parent.display()
            )));
        }
        validate_directory_security(parent, &parent_metadata)?;
        let directory = parent
            .canonicalize()
            .map_err(|error| AppError::io("canonicalize directory", parent, error))?;
        let name = target.file_name().ok_or_else(|| {
            AppError::new(format!(
                "aws-config-helper: target has no file name: {}",
                target.display()
            ))
        })?;
        let target = directory.join(name);
        validate_target(&target)?;

        let lock_path = directory.join(".aws-config-helper.lock");
        if let Ok(metadata) = fs::symlink_metadata(&lock_path)
            && !metadata.is_file()
        {
            return Err(AppError::new(format!(
                "aws-config-helper: lock path is not a regular file: {}",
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
        let lock_metadata = lock
            .metadata()
            .map_err(|error| AppError::io("inspect lock file", &lock_path, error))?;
        if lock_metadata.uid() != current_uid() {
            return Err(AppError::new(format!(
                "aws-config-helper: lock file is not owned by the current user: {}",
                lock_path.display()
            )));
        }
        lock.set_permissions(fs::Permissions::from_mode(0o600))
            .map_err(|error| AppError::io("set lock mode on", &lock_path, error))?;
        lock.lock()
            .map_err(|error| AppError::io("lock", &lock_path, error))?;
        validate_target(&target)?;
        let current = read_regular_file(&target, true)?;

        Ok(Self {
            target,
            directory,
            current,
            _lock: lock,
        })
    }

    pub fn current(&self) -> &[u8] {
        &self.current.bytes
    }

    pub fn publish(self, content: &[u8]) -> Result<bool> {
        if content.len() as u64 > MAX_CONFIG_BYTES {
            return Err(AppError::new(format!(
                "aws-config-helper: completed config exceeds {MAX_CONFIG_BYTES} bytes"
            )));
        }
        if self.current.bytes == content && self.current.mode == Some(0o600) {
            self.ensure_unchanged()?;
            return Ok(false);
        }
        atomic_replace_with_hook(&self, content, |_| Ok(()))?;
        Ok(true)
    }

    fn ensure_unchanged(&self) -> Result<()> {
        // External AWS clients do not take our lock.
        validate_target(&self.target)?;
        if read_regular_file(&self.target, true)? != self.current {
            return Err(self.conflict());
        }
        Ok(())
    }

    fn conflict(&self) -> AppError {
        AppError::new(format!(
            "aws-config-helper: target changed during reconciliation: {}",
            self.target.display()
        ))
    }
}

pub fn read_required(path: &Path) -> Result<Vec<u8>> {
    Ok(read_regular_file(path, false)?.bytes)
}

fn parent_or_current(path: &Path) -> &Path {
    path.parent()
        .filter(|parent| !parent.as_os_str().is_empty())
        .unwrap_or_else(|| Path::new("."))
}

fn ensure_directory(directory: &Path) -> Result<()> {
    match fs::symlink_metadata(directory) {
        Ok(metadata) => {
            if metadata.file_type().is_symlink() || !metadata.is_dir() {
                return Err(AppError::new(format!(
                    "aws-config-helper: target parent is not a real directory: {}",
                    directory.display()
                )));
            }
        }
        Err(error) if error.kind() == io::ErrorKind::NotFound => {
            fs::create_dir_all(directory)
                .map_err(|source| AppError::io("create directory", directory, source))?;
            fs::set_permissions(directory, fs::Permissions::from_mode(0o700))
                .map_err(|source| AppError::io("set directory mode on", directory, source))?;
        }
        Err(error) => return Err(AppError::io("inspect directory", directory, error)),
    }
    Ok(())
}

fn validate_directory_security(path: &Path, metadata: &fs::Metadata) -> Result<()> {
    if metadata.uid() != current_uid() {
        return Err(AppError::new(format!(
            "aws-config-helper: target parent is not owned by the current user: {}",
            path.display()
        )));
    }
    if metadata.mode() & 0o022 != 0 {
        return Err(AppError::new(format!(
            "aws-config-helper: target parent is group- or world-writable: {}",
            path.display()
        )));
    }
    Ok(())
}

fn current_uid() -> u32 {
    // SAFETY: geteuid has no preconditions and does not dereference pointers.
    unsafe { libc::geteuid() }
}

fn validate_target(path: &Path) -> Result<()> {
    match fs::symlink_metadata(path) {
        Ok(metadata) => {
            if metadata.file_type().is_symlink() {
                return Err(AppError::new(format!(
                    "aws-config-helper: target must not be a symlink: {}",
                    path.display()
                )));
            }
            if !metadata.is_file() {
                return Err(AppError::new(format!(
                    "aws-config-helper: target is not a regular file: {}",
                    path.display()
                )));
            }
            if metadata.uid() != current_uid() {
                return Err(AppError::new(format!(
                    "aws-config-helper: target is not owned by the current user: {}",
                    path.display()
                )));
            }
        }
        Err(error) if error.kind() == io::ErrorKind::NotFound => {}
        Err(error) => return Err(AppError::io("inspect target", path, error)),
    }
    Ok(())
}

fn read_regular_file(path: &Path, allow_missing: bool) -> Result<Snapshot> {
    let file = match OpenOptions::new()
        .read(true)
        .custom_flags(libc::O_NOFOLLOW | libc::O_NONBLOCK)
        .open(path)
    {
        Ok(file) => file,
        Err(error) if allow_missing && error.kind() == io::ErrorKind::NotFound => {
            return Ok(Snapshot {
                bytes: Vec::new(),
                mode: None,
            });
        }
        Err(error) => return Err(AppError::io("open", path, error)),
    };
    let metadata = file
        .metadata()
        .map_err(|error| AppError::io("inspect", path, error))?;
    if !metadata.is_file() {
        return Err(AppError::new(format!(
            "aws-config-helper: path is not a regular file: {}",
            path.display()
        )));
    }
    if metadata.len() > MAX_CONFIG_BYTES {
        return Err(AppError::new(format!(
            "aws-config-helper: config exceeds {MAX_CONFIG_BYTES} bytes: {}",
            path.display()
        )));
    }
    let mut bytes = Vec::with_capacity(metadata.len() as usize);
    file.take(MAX_CONFIG_BYTES + 1)
        .read_to_end(&mut bytes)
        .map_err(|error| AppError::io("read", path, error))?;
    if bytes.len() as u64 > MAX_CONFIG_BYTES {
        return Err(AppError::new(format!(
            "aws-config-helper: config exceeds {MAX_CONFIG_BYTES} bytes: {}",
            path.display()
        )));
    }
    Ok(Snapshot {
        bytes,
        mode: Some(metadata.mode() & 0o7777),
    })
}

#[derive(Clone, Copy, Debug, Eq, PartialEq)]
enum PublishStage {
    Write,
    Sync,
    Rename,
    DirectorySync,
}

fn atomic_replace_with_hook<F>(lock: &TargetLock, content: &[u8], mut before: F) -> Result<()>
where
    F: FnMut(PublishStage) -> io::Result<()>,
{
    let target = &lock.target;
    let directory = &lock.directory;
    let mut temporary = Builder::new()
        .prefix(".aws-config-helper.tmp.")
        .tempfile_in(directory)
        .map_err(|error| AppError::io("create temporary file in", directory, error))?;
    temporary
        .as_file_mut()
        .set_permissions(fs::Permissions::from_mode(0o600))
        .map_err(|error| AppError::io("set temporary mode on", temporary.path(), error))?;
    before(PublishStage::Write)
        .map_err(|error| AppError::io("prepare write to", temporary.path(), error))?;
    temporary
        .write_all(content)
        .map_err(|error| AppError::io("write", temporary.path(), error))?;
    before(PublishStage::Sync)
        .map_err(|error| AppError::io("prepare sync of", temporary.path(), error))?;
    temporary
        .as_file_mut()
        .sync_all()
        .map_err(|error| AppError::io("sync", temporary.path(), error))?;
    before(PublishStage::Rename)
        .map_err(|error| AppError::io("prepare rename to", target, error))?;
    if lock.current.mode.is_some() {
        lock.ensure_unchanged()?;
        temporary.persist(target)
    } else {
        temporary.persist_noclobber(target)
    }
    .map_err(|error| match error.error.kind() {
        io::ErrorKind::AlreadyExists => lock.conflict(),
        _ => AppError::io("rename to", target, error.error),
    })?;
    before(PublishStage::DirectorySync)
        .map_err(|error| AppError::committed("prepare directory sync for", directory, error))?;
    sync_directory(directory)
        .map_err(|error| AppError::committed("sync directory", directory, error))?;
    Ok(())
}

fn sync_directory(directory: &Path) -> io::Result<()> {
    match File::open(directory)?.sync_all() {
        Ok(()) => Ok(()),
        Err(error)
            if matches!(
                error.kind(),
                io::ErrorKind::InvalidInput | io::ErrorKind::Unsupported
            ) =>
        {
            Ok(())
        }
        Err(error) => Err(error),
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::os::unix::fs::{MetadataExt, symlink};
    use tempfile::tempdir;

    #[test]
    fn lock_reads_and_publishes_a_private_regular_file() {
        let work = tempdir().unwrap();
        let target = work.path().join("config");
        fs::write(&target, b"old").unwrap();

        let lock = TargetLock::acquire(&target).unwrap();
        assert_eq!(lock.current(), b"old");
        assert!(lock.publish(b"new").unwrap());
        assert_eq!(fs::read(&target).unwrap(), b"new");
        assert_eq!(fs::metadata(&target).unwrap().mode() & 0o7777, 0o600);
        let inode = fs::metadata(&target).unwrap().ino();
        let lock = TargetLock::acquire(&target).unwrap();
        assert!(!lock.publish(b"new").unwrap());
        assert_eq!(fs::metadata(&target).unwrap().ino(), inode);
    }

    #[test]
    fn identical_content_is_replaced_when_the_mode_is_not_private() {
        let work = tempdir().unwrap();
        let target = work.path().join("config");
        fs::write(&target, b"same").unwrap();
        fs::set_permissions(&target, fs::Permissions::from_mode(0o644)).unwrap();
        let inode = fs::metadata(&target).unwrap().ino();

        let lock = TargetLock::acquire(&target).unwrap();
        assert!(lock.publish(b"same").unwrap());

        let metadata = fs::metadata(&target).unwrap();
        assert_eq!(metadata.mode() & 0o7777, 0o600);
        assert_ne!(metadata.ino(), inode);
    }

    #[test]
    fn missing_parent_and_target_are_created_with_private_modes() {
        let work = tempdir().unwrap();
        let directory = work.path().join("home/.aws");
        let target = directory.join("config");

        let lock = TargetLock::acquire(&target).unwrap();
        lock.publish(b"new").unwrap();

        assert_eq!(fs::metadata(&directory).unwrap().mode() & 0o777, 0o700);
        assert_eq!(fs::metadata(&target).unwrap().mode() & 0o7777, 0o600);
    }

    #[test]
    fn target_and_parent_symlinks_are_rejected() {
        let work = tempdir().unwrap();
        let real = work.path().join("real");
        fs::create_dir(&real).unwrap();
        let real_target = real.join("config");
        fs::write(&real_target, b"keep").unwrap();
        let link_target = real.join("link");
        symlink(&real_target, &link_target).unwrap();
        assert!(TargetLock::acquire(&link_target).is_err());
        assert_eq!(fs::read(&real_target).unwrap(), b"keep");

        let parent_link = work.path().join("parent-link");
        symlink(&real, &parent_link).unwrap();
        assert!(TargetLock::acquire(&parent_link.join("config")).is_err());
    }

    #[test]
    fn writable_parent_is_rejected_before_creating_lock_artifacts() {
        let work = tempdir().unwrap();
        let directory = work.path().join("unsafe");
        fs::create_dir(&directory).unwrap();
        fs::set_permissions(&directory, fs::Permissions::from_mode(0o777)).unwrap();

        assert!(TargetLock::acquire(&directory.join("config")).is_err());
        assert!(!directory.join(".aws-config-helper.lock").exists());
    }

    fn assert_no_temporary_files(directory: &Path) {
        assert!(fs::read_dir(directory).unwrap().all(|entry| {
            !entry
                .unwrap()
                .file_name()
                .to_string_lossy()
                .starts_with(".aws-config-helper.tmp.")
        }));
    }

    fn assert_conflict(error: &AppError, target: &Path) {
        assert!(!error.is_committed());
        assert_eq!(
            error.to_string(),
            format!(
                "aws-config-helper: target changed during reconciliation: {}",
                target.display()
            )
        );
    }

    #[test]
    fn private_no_op_rejects_changes_to_content_or_mode() {
        for (content, mode) in [
            ("external", 0o600),
            ("same", 0o644),
            #[cfg(target_os = "linux")]
            ("same", 0o1600),
        ] {
            let work = tempdir().unwrap();
            let target = work.path().canonicalize().unwrap().join("config");
            fs::write(&target, "same").unwrap();
            fs::set_permissions(&target, fs::Permissions::from_mode(0o600)).unwrap();
            let lock = TargetLock::acquire(&target).unwrap();

            fs::write(&target, content).unwrap();
            fs::set_permissions(&target, fs::Permissions::from_mode(mode)).unwrap();
            let error = lock.publish(b"same").unwrap_err();

            assert_conflict(&error, &target);
            assert_eq!(fs::read_to_string(&target).unwrap(), content);
            assert_eq!(fs::metadata(&target).unwrap().mode() & 0o7777, mode);
            assert_no_temporary_files(work.path());
        }
    }

    #[test]
    fn concurrent_edits_removals_and_creations_abort_publication() {
        for (initial, external) in [
            (Some("old"), Some("external")),
            (Some(""), None),
            (None, Some("")),
        ] {
            let work = tempdir().unwrap();
            let target = work.path().join("config");
            if let Some(value) = initial {
                fs::write(&target, value).unwrap();
            }
            let lock = TargetLock::acquire(&target).unwrap();

            let error = atomic_replace_with_hook(&lock, b"new", |stage| {
                if stage == PublishStage::Rename {
                    match external {
                        Some(value) => fs::write(&target, value)?,
                        None => fs::remove_file(&target)?,
                    }
                }
                Ok(())
            })
            .unwrap_err();

            assert_conflict(&error, &lock.target);
            match external {
                Some(value) => assert_eq!(fs::read_to_string(&target).unwrap(), value),
                None => assert!(!target.try_exists().unwrap()),
            }
            assert_no_temporary_files(work.path());
        }
    }

    #[test]
    fn failures_before_rename_preserve_the_target_and_clean_up() {
        for stage in [
            PublishStage::Write,
            PublishStage::Sync,
            PublishStage::Rename,
        ] {
            let work = tempdir().unwrap();
            let target = work.path().join("config");
            fs::write(&target, b"old").unwrap();
            let lock = TargetLock::acquire(&target).unwrap();

            let result = atomic_replace_with_hook(&lock, b"new", |current| {
                if current == stage {
                    Err(io::Error::other("injected failure"))
                } else {
                    Ok(())
                }
            });

            assert!(result.is_err());
            assert!(!result.unwrap_err().is_committed());
            assert_eq!(fs::read(&target).unwrap(), b"old");
            assert_no_temporary_files(work.path());
        }
    }

    #[test]
    fn directory_sync_failure_is_reported_as_committed() {
        let work = tempdir().unwrap();
        let target = work.path().join("config");
        fs::write(&target, b"old").unwrap();
        let lock = TargetLock::acquire(&target).unwrap();

        let error = atomic_replace_with_hook(&lock, b"new", |current| {
            if current == PublishStage::DirectorySync {
                Err(io::Error::other("injected failure"))
            } else {
                Ok(())
            }
        })
        .unwrap_err();

        assert!(error.is_committed());
        assert_eq!(fs::read(&target).unwrap(), b"new");
    }

    #[test]
    fn oversized_input_is_rejected() {
        let work = tempdir().unwrap();
        let target = work.path().join("config");
        fs::write(&target, vec![b'x'; (MAX_CONFIG_BYTES + 1) as usize]).unwrap();
        assert!(read_required(&target).is_err());
    }

    #[test]
    fn oversized_completed_output_is_rejected_before_publish() {
        let work = tempdir().unwrap();
        let target = work.path().join("config");
        fs::write(&target, b"keep").unwrap();
        let lock = TargetLock::acquire(&target).unwrap();

        assert!(
            lock.publish(&vec![b'x'; (MAX_CONFIG_BYTES + 1) as usize])
                .is_err()
        );
        assert_eq!(fs::read(&target).unwrap(), b"keep");
    }
}
