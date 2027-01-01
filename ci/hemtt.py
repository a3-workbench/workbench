"""Stage an unmodified HEMTT release, its license and the matching source."""

import argparse
import hashlib
import subprocess
import tarfile
import zipfile
from pathlib import Path
from tempfile import TemporaryDirectory

VERSION = "1.25.0"
COMMIT = "97c4709a8511f345ac99867429320d0d508a9c21"
SOURCE = "7d52e3457ebc125646fa7a0d8b9a8fd34ef280dcad8cbcd89175e54acf8c3420"
DIGESTS = {
    "linux": "d3e9e0d625097c1b6ba63dd51df3a05b9ef104df5d3f4c7352411ee6d048ba7a",
    "windows": "01b25cbeae375b893270521ef2c8c7ca4fb1f91fd167d82d2af984e5b506ba67",
}


def checked_download(url, destination, expected):
    def matches(path):
        with path.open("rb") as stream:
            return hashlib.file_digest(stream, "sha256").hexdigest() == expected

    if destination.is_file() and matches(destination):
        return
    destination.parent.mkdir(parents=True, exist_ok=True)
    with TemporaryDirectory(dir=destination.parent) as temp:
        archive = Path(temp) / "download"
        subprocess.run(
            [
                "curl",
                "-fsSL",
                "--retry",
                "3",
                "--max-time",
                "180",
                "--proto",
                "=https",
                url,
                "-o",
                archive,
            ],
            check=True,
        )
        if not matches(archive):
            raise ValueError(f"Unexpected SHA-256 for {url}")
        archive.replace(destination)


def stage(target):
    cache = Path(".build/hemtt")
    root = Path("dist") / target
    root.mkdir(parents=True, exist_ok=True)
    binary = "hemtt.exe" if target == "windows" else "hemtt"
    package = cache / f"{target}-x64.zip"
    checked_download(
        f"https://github.com/BrettMayson/HEMTT/releases/download/v{VERSION}/{package.name}",
        package,
        DIGESTS[target],
    )
    source = cache / "source.tar.gz"
    checked_download(
        f"https://codeload.github.com/BrettMayson/HEMTT/tar.gz/{COMMIT}", source, SOURCE
    )
    with tarfile.open(source) as archive:
        license_file = archive.extractfile(f"HEMTT-{COMMIT}/LICENSE")
        (root / "LICENSE-HEMTT.txt").write_bytes(license_file.read())
    (root / "HEMTT-source.tar.gz").write_bytes(source.read_bytes())
    with zipfile.ZipFile(package) as archive:
        executable = root / binary
        executable.write_bytes(archive.read(binary))
        executable.chmod(0o755)


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("target", choices=DIGESTS)
    stage(parser.parse_args().target)
