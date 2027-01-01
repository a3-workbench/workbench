"""Test three fixed CLI invocations through a short-lived loopback fixture."""

import json
import shutil
import subprocess
import tempfile
from http.server import BaseHTTPRequestHandler, HTTPServer
from pathlib import Path
from threading import Thread

HERE = Path(__file__).resolve().parent
CLI = HERE.parents[1] / "dist/linux/a3wb"
CASES = {
    "/mission": ["inspect", "mission"],
    "/empty": ["inspect", "empty"],
    "/help": ["--help"],
}


class Fixture(BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path not in CASES:
            self.send_error(404)
            return

        result = subprocess.run(
            [CLI, *CASES[self.path]],
            cwd=self.server.root,
            env={},
            stdin=subprocess.DEVNULL,
            stdout=subprocess.PIPE,
            timeout=5,
            check=False,  # Inspecting an empty directory should return 1.
        )
        body = str(result.returncode).encode() + b":" + result.stdout
        self.send_response(200)
        self.send_header("Content-Type", "text/plain")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)


def verify(url, root):
    nuclei = shutil.which("nuclei")
    if not nuclei:
        raise SystemExit("Missing nuclei executable")
    result = subprocess.run(
        [
            nuclei,
            "-u",
            url,
            "-t",
            HERE / "cli.yaml",
            "-no-stdin",
            "-disable-update-check",
            "-no-interactsh",
            "-disable-redirects",
            "-retries",
            "0",
            "-silent",
            "-jsonl",
        ],
        cwd=root,
        env={
            "HOME": str(root),
            "DISABLE_NUCLEI_TEMPLATES_PUBLIC_DOWNLOAD": "true",
            "DISABLE_CLOUD_UPLOAD": "true",
            "DO_NOT_TRACK": "1",
        },
        stdin=subprocess.DEVNULL,
        stdout=subprocess.PIPE,
        text=True,
        timeout=30,
        check=True,
    )
    hits = [json.loads(line) for line in result.stdout.splitlines()]
    actual = sorted((hit["matched-at"], hit["matcher-name"]) for hit in hits)
    expected = sorted((url + path, path[1:]) for path in CASES)
    if actual != expected:
        raise SystemExit(f"Expected {expected}, got {actual}")
    print("Verified mission, empty directory and help output.")


def main():
    with (
        tempfile.TemporaryDirectory() as temp,
        HTTPServer(("127.0.0.1", 0), Fixture) as server,
    ):
        server.root = Path(temp)
        (server.root / "empty").mkdir()
        (server.root / "mission").mkdir()
        (server.root / "mission/mission.sqm").write_text("version=54;\n")
        thread = Thread(target=server.serve_forever)
        thread.start()
        try:
            verify(f"http://127.0.0.1:{server.server_port}", server.root)
        finally:
            server.shutdown()
            thread.join()


if __name__ == "__main__":
    main()
