"""Choose an immutable release tag. Fail closed on GitHub API errors."""

import os
import re
import subprocess

VERSION = re.compile(r"v(?:0|[1-9][0-9]*)\.(?:0|[1-9][0-9]*)\.(?:0|[1-9][0-9]*)")


def choose_tag(channel, version, sha, exists):
    if channel == "verify":
        return f"verify-{sha}"
    if channel == "nightly":
        tag = f"nightly-{sha}"
        return None if exists(tag) else tag
    if channel != "stable" or not VERSION.fullmatch(version):
        raise ValueError("Expected a stable version such as v1.2.3")
    if exists(version):
        raise ValueError("A release tag cannot be reused")
    return version


def tag_exists(tag):
    repo = os.environ["GITHUB_REPOSITORY"]
    path = f"repos/{repo}/git/matching-refs/tags/{tag}"
    refs = subprocess.check_output(["gh", "api", path, "--jq", ".[].ref"], text=True)
    return f"refs/tags/{tag}" in refs.splitlines()


if __name__ == "__main__":
    channel = os.environ["CHANNEL"]
    tag = choose_tag(
        channel, os.environ["VERSION"], os.environ["GITHUB_SHA"], tag_exists
    )
    if tag:
        with open(os.environ["GITHUB_OUTPUT"], "a", encoding="utf-8") as output:
            print(f"tag={tag}", f"channel={channel}", sep="\n", file=output)
    else:
        print("A nightly already exists for this commit. Skipping build and release.")
