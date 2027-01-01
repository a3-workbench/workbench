# SPDX-License-Identifier: MPL-2.0
import tempfile
import unittest
from pathlib import Path

from scripts.mission_probe import verify

LOG = b"""16:28:27 Starting mission:
16:28:27  Mission file: A3WBFlightTest
16:28:32 "A3WB_PROBE init world=Altis player=B_Soldier_F local=true addon=true pos=[14545,16765,-0.01]"
16:28:35 "A3WB_GRAPH tick"
16:28:36 "A3WB_GRAPH tick"
16:28:39 "A3WB_PROBE running time=3.003 alive=true fps=51.6"
"""


class TestProbe(unittest.TestCase):
    def test_report(self):
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder) / "test.rpt"
            path.write_bytes(LOG.replace(b"\n", b"\r\n"))
            self.assertIn("verified", verify(path))
            for damaged in (
                LOG.replace(b"addon=true", b"addon=false"),
                LOG.replace(b"alive=true", b"alive=false"),
                LOG.replace(b"14545", b"24545"),
                LOG.replace(b"3.003", b"0.01"),
                LOG + b"Starting mission:\n",
                LOG + b"Error in expression <bad>\n",
                LOG + b"x" * 65537,
            ):
                path.write_bytes(damaged)
                with self.assertRaises(ValueError):
                    verify(path)

    def test_graph_check(self):
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder) / "record.rpt"
            tick = b'"A3WB_GRAPH tick"'
            for record in (
                LOG.replace(tick, b"", 1),
                LOG.replace(tick, tick + b"\n" + tick),
                LOG.replace(tick, b'"A3WB_GRAPH wrong locality"'),
                LOG.replace(b"A3WBFlightTest", b"A3WBFlightTestOld"),
            ):
                path.write_bytes(record)
                with self.assertRaises(ValueError):
                    verify(path)
            path.write_bytes(LOG.replace(tick, b""))
            self.assertIn("Legacy", verify(path, legacy=True))
