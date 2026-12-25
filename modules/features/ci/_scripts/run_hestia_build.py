"""Build the original Hestia installables, recovering missing derivations on demand."""

from __future__ import annotations

import os
import shlex
import subprocess
import sys


def run_prefetch(hestia_bin: str, installables: list[str]) -> int:
    return subprocess.run(
        [hestia_bin, "prefetch", *installables], check=False
    ).returncode


def run_build(installables: list[str]) -> int:
    return subprocess.run(
        ["nix", "build", "--no-link", *installables], check=False
    ).returncode


def recover_prefetch(installables: list[str], attr_prefix: str) -> None:
    # A failed import may already have registered some or all of a grouped row.
    drv_paths = [value.removesuffix("^*") for value in installables]
    missing = subprocess.check_output(
        ["nix-store", "--check-validity", "--print-invalid", *drv_paths], text=True
    ).splitlines()
    if not missing:
        print(
            "::warning::Hestia closure prefetch failed; "
            "falling back to normal Nix substitution",
            file=sys.stderr,
        )
        return

    # An evicted pack can leave a .drv unavailable from any substituter.
    # Recreate the definitions from this revision but keep the matrix paths.
    print(
        "::warning::Hestia closure prefetch failed; "
        f"re-evaluating {attr_prefix} to restore {len(missing)} missing derivation(s)",
        file=sys.stderr,
    )
    subprocess.run(["git", "sparse-checkout", "disable"], check=True)
    subprocess.run(
        [
            "nix",
            "eval",
            "--json",
            f".#{attr_prefix}",
            "--apply",
            "jobs: builtins.mapAttrs (_: job: job.drvPath) jobs",
        ],
        check=True,
        stdout=subprocess.DEVNULL,
    )


def run_matrix_build(hestia_bin: str, installables: list[str], attr_prefix: str) -> int:
    if run_prefetch(hestia_bin, installables) != 0:
        recover_prefetch(installables, attr_prefix)
    return run_build(installables)


def required(name: str) -> str:
    value = os.environ.get(name)
    if not value:
        raise ValueError(f"missing environment variable: {name}")
    return value


def main() -> int:
    installables = shlex.split(required("INSTALLABLES"))
    if not installables:
        raise ValueError("Hestia build has no installables")
    return run_matrix_build(
        required("HESTIA_BIN"), installables, required("HESTIA_ATTR_PREFIX")
    )


if __name__ == "__main__":
    try:
        sys.exit(main())
    except subprocess.CalledProcessError as error:
        print(f"error: {error}", file=sys.stderr)
        sys.exit(error.returncode)
    except (OSError, ValueError) as error:
        print(f"error: {error}", file=sys.stderr)
        sys.exit(1)
