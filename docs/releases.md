# Releases

The Release workflow runs at 04:17 UTC. It checks for `nightly-<full commit SHA>`
before building. An existing tag skips the run. A failed lookup stops it.
Nightlies are development prereleases. They do not move a shared tag.

Use **Actions**, **Release**, **Run workflow** on `master` for a manual run.

- **verify** runs the checks and creates attested workflow artifacts only.
- **nightly** publishes a prerelease if this commit has no nightly tag.
- **stable** takes a new version such as `v1.2.3`. Use only after native release
  qualification. The current packages are development builds.

The workflow runs CI and advanced CodeQL, verifies the portable archives and packages installers, generates
SHA256SUMS and signs SLSA build provenance with GitHub's OIDC identity.
Only the publishing job can write releases. It verifies the attestations,
uploads to a draft and compares the downloaded files before publishing.
If a draft fails, inspect it before retrying. Never replace published assets.
Use a new version or commit to correct a release.

## Verify a download

Download all five packages and SHA256SUMS from the same release. Set COMMIT to
the full commit ID expected for the tag.

```sh
sha256sum --check SHA256SUMS
for file in SHA256SUMS a3-workbench-{linux,windows}-x86_64.zip a3-workbench-linux-x86_64.{AppImage,flatpak} a3-workbench-windows-x86_64-setup.exe; do
  gh attestation verify "$file" --repo a3-workbench/workbench --source-digest "$COMMIT"
done
```

The checksum checks file integrity. The attestation identifies the build
and source revision. The workflow does not claim a certified SLSA level.
