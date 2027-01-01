#!/usr/bin/env bash
set -euo pipefail
# Use the packaging container's SVG renderer and encoders.
podman build -t localhost/a3wb-package -f containers/Packaging.Containerfile containers
tar cf - branding/a3.svg branding/a3-ink.svg |
  podman run --rm --network=none --cap-drop=all --userns=keep-id -i -w /tmp localhost/a3wb-package bash -ec '
  tar xf -
  cd branding
  mkdir png webp
  for mark in a3 a3-ink; do
    for size in 16 24 32 48 64 96 128 256 512 1024; do
      name="$mark-$size"
      rsvg-convert -w "$size" -h "$size" "$mark.svg" -o "png/$name.png"
      cwebp -quiet -lossless "png/$name.png" -o "webp/$name.webp"
      webpinfo "webp/$name.webp" >/dev/null
    done
    convert "png/$mark-256.png" -define icon:auto-resize=256,128,64,48,32,16 "$mark.ico"
  done
  tar cf - png webp a3.ico a3-ink.ico' |
  tar -C branding --no-same-owner -xf -
