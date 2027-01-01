"""Report oversized Odin files and named procedures."""

import os
import re
import sys
from pathlib import Path

FILE_LIMIT = 400
PROC_LIMIT = 80
EXCLUDED = {".git", "build", "dist", "vendor", "third_party"}
PROC = re.compile(r"\b(\w+)\s*::\s*proc\b")
COMMENT = re.compile(r"/\*|\*/")
RAW = re.compile(r"`")
SPECIAL = re.compile(r"""//|/\*|\*/|`|"(?:\\.|[^"\\])*"|'(?:\\.|[^'\\])*'""")


def code_lines(lines):
    """Mask literals and nested comments, retaining original line numbers."""
    depth = 0
    raw = False
    for number, line in enumerate(lines, 1):
        parts = []
        pos = 0
        while True:
            pattern = COMMENT if depth else RAW if raw else SPECIAL
            match = pattern.search(line, pos)
            if not match:
                if not depth and not raw:
                    parts.append(line[pos:])
                break
            token = match.group()
            if depth:
                # Quotes in comments are ordinary text.
                depth += (token == "/*") - (token == "*/")
            elif raw:
                raw = token != "`"
            else:
                parts.append(line[pos : match.start()])
                if token == "//":
                    break
                depth = int(token == "/*")
                raw = token == "`"
                parts.append(" " if depth else "LITERAL")
            pos = match.end()
        code = "".join(parts).strip()
        if code:
            yield number, code


def violations(path):
    source = path.read_text(encoding="utf-8")
    lines = list(code_lines(source.splitlines()))
    if len(lines) > FILE_LIMIT:
        yield f"{path}:1: {len(lines)} code lines (file limit {FILE_LIMIT})"

    name = None
    for index, (number, code) in enumerate(lines):
        if name is None:
            match = PROC.search(code)
            if not match:
                continue
            name = match[1]
            first, start = number, index
            braces = parens = 0
            code = code[match.end() :]
        for char in code:
            if char == "(":
                parens += 1
            elif char == ")":
                parens -= 1
            elif char == "{" and (braces or not parens):
                braces += 1
            elif char == "}" and braces:
                braces -= 1
                if not braces:
                    size = index - start + 1
                    if size > PROC_LIMIT:
                        yield f"{path}:{first}: {name} has {size} code lines (procedure limit {PROC_LIMIT})"
                    name = None
                    break
        if not braces and code.endswith("---"):
            name = None


def main():
    failed = False
    for root, dirs, files in os.walk("."):
        dirs[:] = sorted(set(dirs) - EXCLUDED)
        for filename in sorted(files):
            path = Path(root, filename)
            if path.suffix == ".odin" and not path.is_symlink():
                for message in violations(path):
                    print(message, file=sys.stderr)
                    failed = True
    return int(failed)


if __name__ == "__main__":
    sys.exit(main())
