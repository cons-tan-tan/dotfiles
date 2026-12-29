"""Prune inactive npm temporary files and unused uv cache entries."""

import argparse
import json
import os
import stat
import subprocess
import sys
import tempfile
import time
from contextlib import chdir
from pathlib import Path

RETENTION_SECONDS = 30 * 24 * 60 * 60


def check_client_visibility():
    # lsfd silently omits files held by an unreadable npm client or Git helper.
    clients = subprocess.run(
        [
            "pgrep",
            "--euid",
            str(os.geteuid()),
            "--exact",
            r"(node(js)?|npm|npx)( .*)?|git([ -].*)?",
        ],
        check=False,
        stdout=subprocess.PIPE,
        text=True,
    )
    if clients.returncode == 1:  # No matching process.
        return
    clients.check_returncode()
    for pid in clients.stdout.split():
        proc = Path("/proc") / pid
        try:
            (proc / "cwd").readlink()
            os.listdir(proc / "fd")
            with (proc / "maps").open("rb"):
                pass
        except (FileNotFoundError, ProcessLookupError):
            continue


def activity():
    """Get open inodes (including working directories and mappings) on this device."""
    check_client_visibility()
    root = os.stat(".")
    device = f"{os.major(root.st_dev)}:{os.minor(root.st_dev)}"
    output = subprocess.check_output(
        [
            "lsfd",
            "--threads",
            "--raw",
            "--noheadings",
            "--output",
            "INODE",
            "--filter",
            f'DEV == "{device}"',
        ]
    )
    in_use = {int(line) for line in output.splitlines()}
    if root.st_ino not in in_use:
        raise RuntimeError("lsfd could not see the cleaner's own working directory")
    mounts = json.loads(
        subprocess.check_output(["findmnt", "--list", "--json", "--output", "TARGET"])
    )
    return in_use, [Path(mount["target"]) for mount in mounts["filesystems"]]


def eligible(path, cutoff, in_use, mounts):
    absolute = Path.cwd() / path
    if any(mount.is_relative_to(absolute) for mount in mounts):
        return False
    device = os.stat(".").st_dev
    pending = [path]
    while pending:
        entry = pending.pop()
        info = entry.lstat()
        if (
            info.st_dev != device
            or info.st_uid != os.getuid()
            or info.st_mtime >= cutoff
            or info.st_ino in in_use
        ):
            return False
        if stat.S_ISDIR(info.st_mode):
            pending.extend(entry.iterdir())
        # A link inside an old tree can be unlinked, but never followed.
        elif not stat.S_ISREG(info.st_mode) and (
            entry == path or not stat.S_ISLNK(info.st_mode)
        ):
            return False
    return True


def remove_if_still_idle(path, identity, cutoff):
    # npm allocates a fresh random name for each operation. Isolate the old
    # entry so a new file created at the original name can never be removed.
    # Keep rollback relative to the inspected directory even if it is renamed.
    staging = Path(os.path.basename(tempfile.mkdtemp(prefix=".npm-gc-", dir=".")))
    staged = staging / path.name
    try:
        path.rename(staged)
        if not os.path.samestat(identity, staged.lstat()) or not eligible(
            staged, cutoff, *activity()
        ):
            return False
        # Keep the deletion on this filesystem if a mount appeared after inspection.
        subprocess.run(
            ["rm", "-r", "--one-file-system", "--preserve-root=all", "--", staged],
            check=True,
        )
        return True
    finally:
        if os.path.lexists(staged):
            # If another process claimed the original name, preserve both.
            subprocess.run(
                ["mv", "-T", "--no-copy", "--update=none-fail", "--", staged, path],
                check=True,
            )
        staging.rmdir()


def clean_root(home, root, cutoff, dry_run):
    try:
        if root.resolve(strict=True) != root:
            print(f"Skipping redirected cache path {root}")
            return
    except FileNotFoundError:
        return
    # Relative operations stay anchored to this directory even if an ancestor
    # is replaced. Refuse symlinks in any component of the configured root.
    with chdir(root):
        if Path.cwd() != root or os.stat(".").st_uid != os.getuid():
            raise RuntimeError(f"unexpected cache directory {root}")
        entries = list(Path(".").iterdir())
        if not entries:
            return
        in_use, mounts = activity()
        if any(
            mount != home and mount.is_relative_to(home) and root.is_relative_to(mount)
            for mount in mounts
        ):
            print(f"Skipping mounted cache path {root}")
            return
        for entry in entries:
            try:
                identity = entry.lstat()
                if not eligible(entry, cutoff, in_use, mounts):
                    continue
                if dry_run:
                    print(f"Would remove {root / entry}")
                elif remove_if_still_idle(entry, identity, cutoff):
                    print(f"Removed {root / entry}", flush=True)
            except FileNotFoundError:
                # npm may finish and remove its own temporary files mid-scan.
                continue


def prune_uv():
    result = subprocess.run(
        ["uv", "--color", "never", "cache", "prune"],
        env={**os.environ, "UV_LOCK_TIMEOUT": "0"},
        check=False,
        stderr=subprocess.PIPE,
        text=True,
    )
    # uv also uses exit 2 for configuration and I/O errors.
    if result.returncode == 2 and any(
        line.startswith("error: Timeout (0s) when waiting for lock on ")
        for line in result.stderr.splitlines()
    ):
        print("Skipping busy uv cache")
        return True
    sys.stderr.write(result.stderr)
    return result.returncode == 0


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--dry-run", action="store_true", help="preview npm cleanup and skip uv"
    )
    args = parser.parse_args()
    home = Path.home()
    cutoff = time.time() - RETENTION_SECONDS
    success = True
    for cache in (".npm", ".cache/npm"):
        root = home / cache / "_cacache/tmp"
        try:
            clean_root(home, root, cutoff, args.dry_run)
        except (
            OSError,
            RuntimeError,
            ValueError,
            subprocess.CalledProcessError,
        ) as error:
            print(f"Could not clean {root}: {error}", file=sys.stderr)
            success = False
    if not args.dry_run and not prune_uv():
        success = False
    return 0 if success else 1


if __name__ == "__main__":
    sys.exit(main())
