"""Validate and normalize the matrix emitted by Hestia."""

import json
import os
import re
import shlex
import sys
from collections.abc import Sequence

UINT64_MAX = 18_446_744_073_709_551_615
DRV_PATH = r"/nix/store/[0-9abcdfghijklmnpqrsvwxyz]{32}-[A-Za-z0-9+._?=-]+\.drv"
INSTALLABLE_PATTERN = re.compile(rf"{DRV_PATH}\^\*")
RunnerKey = tuple[str, tuple[str, ...]]


def require_env(name: str) -> str:
    value = os.environ.get(name)
    if value is None:
        raise ValueError(f"missing environment variable: {name}")
    return value


def is_nonempty_string(value: object) -> bool:
    return isinstance(value, str) and bool(value)


def validate_row(row: object, expected_system: str) -> str:
    match row:
        case {"drvPath": str() as drv_path} if drv_path:
            labels = row.get("os")
        case dict():
            raise ValueError("Hestia matrix row has an invalid drvPath")
        case _:
            raise ValueError("Hestia matrix row must be an object")

    if not (
        is_nonempty_string(row.get("name"))
        and is_nonempty_string(row.get("installables"))
        and isinstance(labels, list)
        and labels
        and all(map(is_nonempty_string, labels))
    ):
        raise ValueError("Hestia matrix row has invalid build fields")

    if row.get("system") != expected_system:
        raise ValueError("Hestia matrix row belongs to another system")
    return drv_path


def validated_rows(
    raw_matrix: str,
    any_jobs: str,
    expected_system: str,
) -> list[dict[str, object]]:
    try:
        matrix = json.loads(raw_matrix)
    except json.JSONDecodeError as error:
        raise ValueError("Hestia matrix is not valid JSON") from error

    match matrix:
        case {"include": list() as rows}:
            expected_any_jobs = "true" if rows else "false"
        case _:
            raise ValueError("Hestia matrix must contain an include array")

    if any_jobs != expected_any_jobs:
        raise ValueError("Hestia any-jobs output does not match its matrix")
    if len(rows) > 256:
        raise ValueError("Hestia matrix exceeds 256 rows")

    drv_paths = [validate_row(row, expected_system) for row in rows]
    if len(drv_paths) != len(set(drv_paths)):
        raise ValueError("Hestia matrix contains duplicate drvPaths")
    return rows


def encode_matrix(rows: Sequence[dict[str, object]]) -> str:
    return json.dumps({"include": rows}, ensure_ascii=False, separators=(",", ":"))


def runner_key(row: dict[str, object]) -> RunnerKey:
    return str(row["system"]), tuple(sorted(str(label) for label in row["os"]))


def installables(row: dict[str, object]) -> list[str]:
    raw = row["installables"]
    values = shlex.split(raw) if isinstance(raw, str) else []
    if not values or not all(INSTALLABLE_PATTERN.fullmatch(value) for value in values):
        raise ValueError(f"invalid Hestia installables for {row.get('name')}")
    return values


def matrix_assignments(rows: Sequence[dict[str, object]]) -> dict[str, RunnerKey]:
    result: dict[str, RunnerKey] = {}
    for row in rows:
        values = installables(row)
        if len(values) != len(set(values)):
            raise ValueError("matrix row contains duplicate installables")
        if f"{row['drvPath']}^*" not in values:
            raise ValueError("matrix row representative is not scheduled")
        assignment = runner_key(row)
        for value in values:
            if value in result:
                raise ValueError("matrix schedules an installable more than once")
            result[value] = assignment
    return result


def validate_conservation(
    original: dict[str, RunnerKey], optimized: Sequence[dict[str, object]]
) -> None:
    if original != matrix_assignments(optimized):
        raise ValueError("optimized matrix does not conserve Hestia assignments")


def validate_manifest_version(raw_version: str, any_jobs: str) -> str:
    if not re.fullmatch(r"0|[1-9][0-9]*", raw_version):
        raise ValueError("Hestia manifest version is invalid for its matrix")
    version = int(raw_version)
    if version > UINT64_MAX or (any_jobs == "true" and version == 0):
        raise ValueError("Hestia manifest version is invalid for its matrix")
    return raw_version


def validate_output_limit(raw_limit: str) -> int:
    if not re.fullmatch(r"[1-9][0-9]*", raw_limit):
        raise ValueError("invalid Hestia matrix output limit")
    return int(raw_limit)


def main() -> None:
    any_jobs = require_env("HESTIA_ANY_JOBS")
    system = require_env("SYSTEM")
    rows = validated_rows(require_env("HESTIA_MATRIX"), any_jobs, system)
    original_matrix = os.environ.get("HESTIA_ORIGINAL_MATRIX")
    if original_matrix is None:
        matrix_assignments(rows)
    else:
        original = validated_rows(original_matrix, any_jobs, system)
        validate_conservation(matrix_assignments(original), rows)
    matrix = encode_matrix(rows)
    manifest_version = validate_manifest_version(
        require_env("HESTIA_MANIFEST_VERSION"), any_jobs
    )
    output_limit = validate_output_limit(
        os.environ.get("MATRIX_OUTPUT_MAX_CHARS", "499000")
    )
    if len(matrix) > output_limit:
        raise ValueError("Hestia matrix exceeds the GitHub job output limit")

    with open(require_env("GITHUB_OUTPUT"), "a", encoding="utf-8") as output:
        output.write(f"matrix={matrix}\n")
        output.write(f"any-jobs={any_jobs}\n")
        output.write(f"manifest-version={manifest_version}\n")


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError) as error:
        print(f"error: {error}", file=sys.stderr)
        sys.exit(1)
