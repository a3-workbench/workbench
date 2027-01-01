"""Create a portable development archive and check the exact payload."""

import argparse
import zipfile
from pathlib import Path

NOTICES = ["LICENSE", "LEGAL.md"]
TARGETS = {
    "linux": ["a3wb", "a3-workbench", "libSDL3.so.0", "hemtt"],
    "windows": ["a3wb.exe", "a3-workbench.exe", "SDL3.dll", "hemtt.exe"],
}


def package(target):
    root = Path("dist") / target
    files = TARGETS[target] + [
        "LICENSE-Odin.txt",
        "LICENSE-SDL3.txt",
        "LICENSE-Adwaita.txt",
        "LICENSE-Icons.txt",
        "workbench.svg",
        "LICENSE-HEMTT.txt",
        "HEMTT-source.tar.gz",
    ]
    archive = root.parent / f"a3-workbench-{target}-x86_64.zip"
    with zipfile.ZipFile(archive, "w", zipfile.ZIP_DEFLATED) as output:
        for name in files:
            source = root / name
            if source.is_symlink() or not source.stat().st_size:
                raise ValueError(f"Invalid build output: {source}")
            output.write(source, name)
        for name in NOTICES:
            source = Path(name)
            if source.is_symlink() or not source.is_file() or not source.stat().st_size:
                raise ValueError(f"Invalid distribution notice: {source}")
            output.write(source)
    with zipfile.ZipFile(archive) as check:
        if check.namelist() != files + NOTICES or check.testzip():
            raise ValueError(f"Invalid contents: {archive}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("target", choices=TARGETS)
    package(parser.parse_args().target)
