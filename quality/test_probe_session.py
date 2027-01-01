# SPDX-License-Identifier: MPL-2.0
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import Mock, patch

from quality.test_probe import LOG
from scripts import probe_session as session
from scripts.mission_probe import Report


class TestSession(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        root = Path(tmp.name)
        self.stage, self.game, self.logs = root / "stage", root / "game", root / "logs"
        self.logs.mkdir()
        (self.game / "Missions").mkdir(parents=True)
        (self.game / "arma3_x64.exe").touch()
        source = self.stage / (session.MISSION + ".Altis")
        source.mkdir(parents=True)
        for name in session.FILES:
            (source / name).write_bytes(b"fixture")
        addon = self.stage / session.MOD / session.PBO
        addon.parent.mkdir(parents=True)
        addon.write_bytes(b"addon")
        self.run_id = session.Session()
        self.mission = self.game / "Missions" / (self.run_id.name + ".Altis")
        self.mod = self.game / self.run_id.mod
        self.record = LOG.replace(b"A3WBFlightTest", self.run_id.name.encode())

    def launch(self):
        with patch.object(session, "Session", return_value=self.run_id):
            return session.run(self.stage, self.game, self.logs, ["steam"], 5, Report)

    def clean(self):
        self.assertFalse(self.mission.exists())
        self.assertFalse(self.mod.exists())

    def test_requires_explicit_launch(self):
        result = subprocess.run(
            [
                sys.executable,
                "scripts/mission_probe.py",
                "run",
                self.stage,
                self.game,
                self.logs,
                "--steam",
                self.stage / "no-executable",
            ],
            text=True,
            capture_output=True,
            check=False,
        )
        self.assertEqual(result.returncode, 2)
        self.assertIn("--launch", result.stderr)
        self.clean()

    def test_existing_mod(self):
        self.mod.mkdir()
        with patch("subprocess.Popen") as start, self.assertRaises(FileExistsError):
            self.launch()
        start.assert_not_called()
        self.assertFalse(self.mission.exists())
        self.assertTrue(self.mod.exists())

    def test_modified_files_are_preserved(self):
        with (
            self.assertRaisesRegex(OSError, "Preserved"),
            session.install(self.stage, self.game, self.run_id),
        ):
            (self.mission / "mission.sqm").write_bytes(b"changed")
            (self.mission / "private").touch()
        self.assertEqual((self.mission / "mission.sqm").read_bytes(), b"changed")
        self.assertTrue((self.mission / "private").exists())
        self.assertFalse(self.mod.exists())

    def test_launch_failed(self):
        with (
            patch("subprocess.Popen", side_effect=FileNotFoundError),
            self.assertRaises(FileNotFoundError),
        ):
            self.launch()
        self.clean()
        with (
            patch("subprocess.Popen") as start,
            self.assertRaises(subprocess.CalledProcessError),
        ):
            start.return_value.poll.return_value = 1
            self.launch()
        self.clean()

    def test_stale_and_timeout(self):
        (self.logs / "old.rpt").write_bytes(self.record)
        with (
            patch("subprocess.Popen") as start,
            patch("time.monotonic", side_effect=[0, 1, 2, 8]),
            patch("time.sleep"),
            self.assertRaises(TimeoutError),
        ):
            start.return_value.poll.return_value = 0
            self.launch()
        self.clean()

    def test_incremental_read(self):
        log = self.logs / "new.RPT"

        def send(command):
            self.assertEqual(command, self.run_id.command(["steam"]))
            self.assertIn(f"-mod={self.mod.name}", command)
            self.assertTrue((self.mod / session.PBO).is_file())
            self.assertTrue((self.mission / "probe.sqf").is_file())
            log.write_bytes(self.record[:-10])
            return process

        def finish(_):
            with log.open("ab") as stream:
                stream.write(self.record[-10:])

        process = Mock()
        with (
            patch("subprocess.Popen", side_effect=send),
            patch("time.sleep", side_effect=finish) as sleep,
        ):
            process.poll.return_value = 0
            self.assertEqual(self.launch(), log)
            sleep.assert_called_once()
        self.clean()
