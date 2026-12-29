use std::ffi::OsStr;
use std::fs;
use std::os::unix::ffi::OsStrExt;
use std::path::{Component, Path, PathBuf, absolute};

use crate::error::{AppError, Result};
use crate::filesystem::parent_or_current;

pub fn validate(nix_conf: &Path, target: &Path) -> Result<()> {
    let metadata = fs::metadata(nix_conf).map_err(|error| {
        AppError::new(format!(
            "apply-nix-settings: nix.conf not found: {}: {error}",
            nix_conf.display()
        ))
    })?;
    if !metadata.is_file() {
        return Err(AppError::new(format!(
            "apply-nix-settings: nix.conf is not a regular file: {}",
            nix_conf.display()
        )));
    }
    let expected = normalize_parent(target).map_err(|error| {
        AppError::new(format!(
            "apply-nix-settings: cannot resolve target directory for {}: {error}",
            target.display()
        ))
    })?;
    let content = fs::read(nix_conf).map_err(|error| AppError::io("read", nix_conf, error))?;
    let base = parent_or_current(nix_conf);

    let found = content
        .split(|&byte| byte == b'\n')
        .filter_map(|line| resolve_include(base, line))
        .any(|path| path == expected);

    if found {
        Ok(())
    } else {
        Err(AppError::new(format!(
            "apply-nix-settings: {} does not include {}",
            nix_conf.display(),
            target.display()
        )))
    }
}

fn resolve_include(base: &Path, line: &[u8]) -> Option<PathBuf> {
    let mut fields = line
        .split(|&byte| byte == b'#')
        .next()?
        .split(|&byte| matches!(byte, b' ' | b'\t' | b'\r'))
        .filter(|field| !field.is_empty());
    let (Some(b"include" | b"!include"), Some(path), None) =
        (fields.next(), fields.next(), fields.next())
    else {
        return None;
    };

    // Nix collapses .. in include paths before following symlinks.
    let path = absolute(base.join(OsStr::from_bytes(path))).ok()?;
    let mut candidate = PathBuf::new();
    for component in path.components() {
        if component == Component::ParentDir {
            candidate.pop();
        } else {
            candidate.push(component);
        }
    }
    normalize_parent(&candidate).ok()
}

fn normalize_parent(path: &Path) -> std::io::Result<PathBuf> {
    let parent = parent_or_current(path);
    let name = path
        .file_name()
        .ok_or_else(|| std::io::Error::other("path has no file name"))?;
    Ok(parent.canonicalize()?.join(name))
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::os::unix::fs::symlink;
    use tempfile::tempdir;

    #[test]
    fn accepts_relative_absolute_and_bang_includes() {
        let work = tempdir().unwrap();
        let target = work.path().join("nix.custom.conf");
        for directive in [
            b"include nix.custom.conf\n".as_slice(),
            b"!include nix.custom.conf\n",
            b"\tinclude\tnix.custom.conf#adjacent comment\r\n",
            b"!include\rnix.custom.conf\r\n",
            format!("include {}\n", target.display()).as_bytes(),
        ] {
            let nix_conf = work.path().join("nix.conf");
            fs::write(&nix_conf, directive).unwrap();
            validate(&nix_conf, &target).unwrap();
        }
    }

    #[test]
    fn compares_symlinked_ancestors_physically() {
        let work = tempdir().unwrap();
        let real = work.path().join("real");
        let link = work.path().join("link");
        fs::create_dir(&real).unwrap();
        symlink(&real, &link).unwrap();
        let target = link.join("nix.custom.conf");
        let nix_conf = work.path().join("nix.conf");
        fs::write(
            &nix_conf,
            format!("!include {}/nix.custom.conf\n", real.display()),
        )
        .unwrap();
        validate(&nix_conf, &target).unwrap();
    }

    #[test]
    fn resolves_include_parents_before_following_symlinks() {
        let work = tempdir().unwrap();
        let child = work.path().join("second/child");
        fs::create_dir_all(&child).unwrap();
        symlink(&child, work.path().join("jump")).unwrap();
        let nix_conf = work.path().join("nix.conf");
        fs::write(&nix_conf, b"include jump/../nix.custom.conf\n").unwrap();

        validate(&nix_conf, &work.path().join("nix.custom.conf")).unwrap();
        let physical_target = work.path().join("jump/../nix.custom.conf");
        let error = validate(&nix_conf, &physical_target).unwrap_err();
        assert!(error.to_string().contains("does not include"));
    }

    #[test]
    fn rejects_another_file_and_does_not_parse_comments_or_quotes() {
        let work = tempdir().unwrap();
        let target = work.path().join("nix.custom.conf");
        let nix_conf = work.path().join("nix.conf");
        for line in [
            b"include other.conf\n".as_slice(),
            b"# include nix.custom.conf\n",
            b"include \"nix.custom.conf\"\n",
            b"include nix.custom.conf ignored\n",
            b"!include nix.custom.conf ignored\n",
            b"include\x0cnix.custom.conf\n",
        ] {
            fs::write(&nix_conf, line).unwrap();
            let error = validate(&nix_conf, &target).unwrap_err();
            assert!(error.to_string().contains("does not include"));
        }
    }
}
