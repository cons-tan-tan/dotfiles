"""Contracts retained when removing the CI telemetry wrappers."""

from __future__ import annotations

import sys
import unittest
from io import StringIO
from pathlib import Path
from unittest.mock import patch

SCRIPT_DIR = Path(__file__).parents[1] / "_scripts"
sys.path.insert(0, str(SCRIPT_DIR))

from capture_hestia_eval import capture, command


class EvaluationTests(unittest.TestCase):
    def run_capture(self, stream, exit_code=0):
        with (
            patch("capture_hestia_eval.subprocess.Popen") as popen,
            patch("capture_hestia_eval.sys.stdout", new=StringIO()) as output,
            patch("capture_hestia_eval.sys.stderr", new=StringIO()) as error,
        ):
            process = popen.return_value.__enter__.return_value
            process.stdout = StringIO(stream)
            process.wait.return_value = exit_code
            code = capture(["--flake", ".#checks"])
            self.assertEqual(popen.call_args.args[0], command(["--flake", ".#checks"]))
            return code, output.getvalue(), error.getvalue()

    def test_stream_is_preserved_including_non_record_lines(self):
        stream = '{"attr":"quality"}\n\nnot-json\n[]\n'
        code, output, error = self.run_capture(stream)
        self.assertEqual((code, output, error), (0, stream, ""))

    def test_evaluation_resource_and_network_limits_are_preserved(self):
        self.assertEqual(
            command(["--flake", ".#checks"]),
            [
                "nix-eval-jobs",
                "--workers",
                "1",
                "--max-memory-size",
                "12288",
                "--option",
                "stalled-download-timeout",
                "30",
                "--option",
                "filetransfer-retry-attempts",
                "2",
                "--flake",
                ".#checks",
            ],
        )

    def test_conflicting_groups_fail_after_streaming_and_keep_child_failure(self):
        stream = (
            '{"drvPath":"/nix/store/shared.drv","meta":{"hestia":{"group":"first"}}}\n'
            '{"drvPath":"/nix/store/shared.drv","meta":{"hestia":{"group":"second"}}}\n'
        )
        code, output, error = self.run_capture(stream)
        self.assertEqual((code, output), (1, stream))
        self.assertIn("Hestia derivations have conflicting groups", error)
        self.assertEqual(self.run_capture(stream, exit_code=42)[0], 42)

    def test_aliases_in_the_same_group_are_allowed(self):
        line = (
            '{"drvPath":"/nix/store/shared.drv","meta":{"hestia":{"group":"first"}}}\n'
        )
        self.assertEqual(self.run_capture(line + line)[0], 0)


if __name__ == "__main__":
    unittest.main()
