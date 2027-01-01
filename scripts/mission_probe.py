# SPDX-License-Identifier: MPL-2.0
"""Stage a disposable Workbench test project or verify its single-player RPT."""

import argparse
import re
import shutil
import subprocess
import sys
from pathlib import Path

INIT = """
diag_log format ["A3WB_PROBE init world=%1 player=%2 local=%3 addon=%4 pos=%5",worldName,typeOf player,local player,isClass (configFile >> "CfgPatches" >> "wbprobe_main"),getPosATL player];
[] spawn {
    waitUntil {time > 3};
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
    with (mission / "initPlayerLocal.sqf").open("a", encoding="utf-8") as script:
        script.write(INIT)
    addon = stage / "WBProbe"
    subprocess.run([cli, "build", addon], check=True)
    build = addon / ".hemttout" / "build"
    if not (build / "addons" / "wbprobe_main.pbo").is_file():
        raise ValueError("Build did not produce the expected PBO")
    shutil.copytree(build, stage / "@WBProbe")
    print(f"Staged {mission.name} and @WBProbe in {stage}. No game started.")


def verify(report):
    started = initialized = running = False
    with report.open("rb") as stream:
        while raw := stream.readline(65537):
            if len(raw) > 65536:
                raise ValueError("RPT line exceeds 64 KiB")
            line = raw.strip()
            if b"Starting mission:" in line:
                started = initialized = running = False
            if line.endswith(b"Mission file: A3WBFlightTest"):
                started = True
            if not started:
                continue
            if any(
                x in line
                for x in (
                    b"Error in expression",
                    b"Error Undefined variable",
                    b"Exception code:",
                )
            ):
                raise ValueError("Runtime error during test")
            if match := UNIT.search(line):
                east, north, height = map(float, match.groups())
                initialized = (
                    abs(east - 14545) < 2 and abs(north - 16765) < 2 and abs(height) < 1
                )
            if initialized and (match := RUN.search(line)):
                time, fps = map(float, match.groups())
                running = 3 <= time < 3600 and 0 < fps < 100000
    if not (started and initialized and running):
        raise ValueError(
            "Missing mission start, local player, addon or simulation progress"
        )
    return "Altis player, spawn position, local addon and simulation progress verified."


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    sub = parser.add_subparsers(dest="action", required=True)
    stage = sub.add_parser("prepare")
    stage.add_argument("cli", type=Path)
    stage.add_argument("stage", type=Path)
    sub.add_parser("check").add_argument("report", type=Path)
    args = parser.parse_args()
    try:
        if args.action == "prepare":
            prepare(args.cli, args.stage)
        else:
            print(verify(args.report))
    except (OSError, ValueError, subprocess.CalledProcessError) as error:
        sys.exit(str(error))


if __name__ == "__main__":
    main()
