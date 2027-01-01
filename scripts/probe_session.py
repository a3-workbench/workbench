# SPDX-License-Identifier: MPL-2.0
"""Opt-in Steam launch and per-session RPT assertions for the Altis fixture."""

import secrets
import stat
import subprocess
import sys
import time
from contextlib import contextmanager
from pathlib import Path

MISSION = "A3WBFlightTest"
MOD = "@WBProbe"
PBO = Path("addons/wbprobe_main.pbo")
FILES = (
    "mission.sqm",
    "description.ext",
    "initServer.sqf",
    "init.sqf",
    "initPlayerLocal.sqf",
    "probe.sqf",
)


class Session:
    def __init__(self):
        suffix = secrets.token_hex(6)
        self.name = MISSION + suffix
        self.mod = MOD + suffix

    def command(self, steam):
        return [
            *steam,
            "-applaunch",
            "107410",
            "-noLauncher",
            "-noSplash",
            "-window",
            "-world=empty",
            "-mod=" + self.mod,
            f"-init=playMission['','{self.name}.Altis',true]",
        ]


def fixture(stage):
    source = stage / (MISSION + ".Altis")
    files = {Path(name): (source / name).read_bytes() for name in FILES}
    addon = {PBO: (stage / MOD / PBO).read_bytes()}
    if not all(files.values()) or not addon[PBO]:
        raise ValueError("Incomplete fixture. Prepare a new test project.")
    return files, addon


@contextmanager
def install(stage, game, session):
    """Create exclusive paths and undo only our own unchanged writes."""
    files, addon = fixture(stage)
    mission = game / "Missions" / (session.name + ".Altis")
    mod = game / session.mod
    dirs = {}
    written = {}
    leftovers = []
    try:
        for folder in (mission, mod, mod / "addons"):
            folder.mkdir()
            dirs[folder] = folder.stat()
        for directory, items in ((mission, files), (mod, addon)):
            for name, data in items.items():
                path = directory / name
                with path.open("xb") as out:
                    written[path] = (path.stat(), data)
                    out.write(data)
        yield
    finally:
        for path, (identity, data) in written.items():
            try:
                current = path.lstat()
                if (
                    not stat.S_ISREG(current.st_mode)
                    or (identity.st_dev, identity.st_ino)
                    != (current.st_dev, current.st_ino)
                    or current.st_size != len(data)
                    or path.read_bytes() != data
                ):
                    leftovers.append(path)
                    continue
                path.unlink()
            except FileNotFoundError:
                pass
            except OSError:
                leftovers.append(path)
        for folder, original in reversed(dirs.items()):
            try:
                current = folder.lstat()
                if stat.S_ISDIR(current.st_mode) and (
                    original.st_dev,
                    original.st_ino,
                ) == (current.st_dev, current.st_ino):
                    folder.rmdir()
                else:
                    leftovers.append(folder)
            except FileNotFoundError:
                pass
            except OSError:
                leftovers.append(folder)
        if leftovers:
            message = "Preserved modified or busy paths: " + ", ".join(
                map(str, leftovers)
            )
            if sys.exc_info()[0] is None:
                raise OSError(message)
            print(message, file=sys.stderr)


def reports_in(folder):
    for path in folder.iterdir():
        if path.suffix.lower() == ".rpt" and not path.is_symlink() and path.is_file():
            yield path


def wait_report(folder, session, timeout, parser, existing, process):
    deadline = time.monotonic() + timeout
    readers = {}
    while time.monotonic() < deadline:
        status = process.poll()
        if status not in (None, 0):
            raise subprocess.CalledProcessError(status, process.args)
        for path in reports_in(folder):
            if path in existing:
                continue
            info = path.stat()
            key = (path, info.st_dev, info.st_ino)
            pos, check = readers.get(key, (0, None))
            if check is None or info.st_size < pos:
                pos, check = 0, parser(session.name)
            if info.st_size == pos:
                continue
            with path.open("rb") as stream:
                stream.seek(pos)
                # Limit each poll so even a continuously growing log can time out.
                for _ in range(8192):
                    line = stream.readline(65537)
                    if not line.endswith(b"\n"):
                        if len(line) > 65536:
                            raise ValueError("RPT line exceeds 64 KiB")
                        break
                    check.feed(line)
                    pos += len(line)
            readers[key] = pos, check
            if check.passed:
                return path
        time.sleep(min(0.5, max(0, deadline - time.monotonic())))
    raise TimeoutError(f"No complete RPT for {session.name} within {timeout}s")


def run(stage, game, folder, steam, timeout, parser):
    if not (game / "arma3_x64.exe").is_file() or not folder.is_dir():
        raise ValueError("Expected an Arma 3 installation and its local RPT directory")
    session = Session()
    with install(stage, game, session):
        print(f"Launching {session.name}. Review the Steam prompt.", flush=True)
        existing = set(reports_in(folder))
        process = subprocess.Popen(session.command(steam))
        try:
            result = wait_report(folder, session, timeout, parser, existing, process)
        finally:
            # Steam may stay open independently of the test. Never kill it.
            process.poll()
    return result
