# SPDX-License-Identifier: MPL-2.0
"""Stage a disposable Workbench test project or verify its single-player RPT."""

import argparse
import re
import shutil
import subprocess
import sys
from pathlib import Path

if __package__:
    from . import probe_session
else:
    import probe_session

GRAPH = (
    b"A3GRAPH\t1\tClient\tprobe.sqf\t0\t0\t0\t0\t8\n"
    b"If_Client\t0\t0\t\n"
    b"Repeat\t0\t0\t2\n"
    b"Wait\t0\t0\t0.25\n"
    b"Log\t0\t0\tA3WB_GRAPH tick\n"
    b"End\t0\t0\t\n"
    b"Else\t0\t0\t\n"
    b"Log\t0\t0\tA3WB_GRAPH wrong locality\n"
    b"End\t0\t0\t\n"
)

INIT = """
diag_log format ["A3WB_PROBE init world=%1 player=%2 local=%3 addon=%4 pos=%5",worldName,typeOf player,local player,isClass (configFile >> "CfgPatches" >> "wbprobe_main"),getPosATL player];
[] spawn {
    private _graph = [] execVM "probe.sqf";
    waitUntil {time > 3 && scriptDone _graph};
    diag_log format ["A3WB_PROBE running time=%1 alive=%2 fps=%3",time,alive player,diag_fps];
};
"""

UNIT = re.compile(
    rb'"A3WB_PROBE init world=Altis player=B_Soldier_F local=true addon=true '
    rb'pos=\[([\d.e+-]+),([\d.e+-]+),([\d.e+-]+)\]"$'
)
RUN = re.compile(rb'"A3WB_PROBE running time=([\d.e+-]+) alive=true fps=([\d.e+-]+)"$')


def prepare(cli, stage):
    cli = cli.resolve(strict=True)
    stage.mkdir(exist_ok=False)
    for kind, name in [("mission", "A3WBFlightTest"), ("mod", "WBProbe")]:
        subprocess.run([cli, "new", kind, name, stage], check=True)
    mission = stage / "A3WBFlightTest.Altis"
    graph = stage / "probe.a3graph"
    graph.write_bytes(GRAPH)
    with (mission / "probe.sqf").open("xb") as source:
        subprocess.run([cli, "graph", graph], stdout=source, check=True)
    with (mission / "initPlayerLocal.sqf").open("a", encoding="utf-8") as script:
        script.write(INIT)
    addon = stage / "WBProbe"
    subprocess.run([cli, "build", addon], check=True)
    build = addon / ".hemttout" / "build"
    if not (build / "addons" / "wbprobe_main.pbo").is_file():
        raise ValueError("Build did not produce the expected PBO")
    shutil.copytree(build, stage / "@WBProbe")
    print(f"Staged {mission.name} and @WBProbe in {stage}. No game started.")


class Report:
    def __init__(self, name, legacy=False):
        self.expected_ticks = 0 if legacy else 2
        self.target = b"Mission file: " + name.encode("ascii")
        self.reset()

    def reset(self):
        self.started = self.initialized = self.passed = False
        self.ticks = 0

    def feed(self, raw):
        if len(raw) > 65536:
            raise ValueError("RPT line exceeds 64 KiB")
        line = raw.strip()
        if b"Starting mission:" in line or b"Mission file:" in line:
            self.reset()
            self.started = line.endswith(self.target)
            return
        if not self.started:
            return
        if any(
            x in line
            for x in (
                b"Error in expression",
                b"Error Undefined variable",
                b"Exception code:",
                b"A3WB_GRAPH wrong locality",
                b"Script probe.sqf not found",
            )
        ):
            raise ValueError("Runtime error during test")
        if match := UNIT.search(line):
            east, north, height = map(float, match.groups())
            if self.initialized or not (
                abs(east - 14545) < 2 and abs(north - 16765) < 2 and abs(height) < 1
            ):
                raise ValueError("Unexpected player initialization or position")
            self.initialized = True
        elif b"A3WB_PROBE init " in line:
            raise ValueError("Unexpected player, locality or addon")
        elif line.endswith(b'"A3WB_GRAPH tick"'):
            self.ticks += 1
            if not self.initialized or self.ticks > 2:
                raise ValueError("Unexpected graph execution order")
        elif match := RUN.search(line):
            time, fps = map(float, match.groups())
            if not (
                self.initialized
                and self.ticks == self.expected_ticks
                and 3 <= time < 3600
                and 0 < fps < 100000
            ):
                raise ValueError("Expected two graph ticks and a running simulation")
            self.passed = True
        elif b"A3WB_PROBE running " in line:
            raise ValueError("Invalid simulation result")


def verify(report, name=probe_session.MISSION, legacy=False):
    check = Report(name, legacy)
    with report.open("rb") as stream:
        while raw := stream.readline(65537):
            check.feed(raw)
    if not check.passed:
        raise ValueError(
            "Missing mission start, player, graph ticks or simulation progress"
        )
    if legacy:
        return "Legacy player, addon and simulation verified. No graph check."
    return "Altis player, addon, SQF graph and simulation progress verified."


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    sub = parser.add_subparsers(dest="action", required=True)
    stage = sub.add_parser("prepare")
    stage.add_argument("cli", type=Path)
    stage.add_argument("stage", type=Path)
    check = sub.add_parser("check")
    check.add_argument("report", type=Path)
    check.add_argument("--legacy", action="store_true")
    check.add_argument("--mission", default=probe_session.MISSION)
    run = sub.add_parser("run")
    run.add_argument("stage", type=Path)
    run.add_argument("game", type=Path)
    run.add_argument("reports", type=Path)
    run.add_argument("--launch", action="store_true", required=True)
    run.add_argument("--timeout", type=int, default=180)
    run.add_argument("--steam", default="steam")
    run.add_argument("--flatpak", action="store_true")
    args = parser.parse_args()
    try:
        if args.action == "prepare":
            prepare(args.cli, args.stage)
        elif args.action == "run":
            if not 1 <= args.timeout <= 3600:
                parser.error("Set a timeout between 1 and 3600 seconds")
            command = (
                ["flatpak", "run", "com.valvesoftware.Steam"]
                if args.flatpak
                else [args.steam]
            )
            report = probe_session.run(
                args.stage, args.game, args.reports, command, args.timeout, Report
            )
            print(
                f"Verified player, addon and SQF graph in {report.name}. Close the test session."
            )
        else:
            print(verify(args.report, args.mission, args.legacy))
    except (OSError, ValueError, subprocess.CalledProcessError) as error:
        sys.exit(str(error))


if __name__ == "__main__":
    main()
