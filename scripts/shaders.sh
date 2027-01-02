#!/usr/bin/env bash
# SPDX-License-Identifier: MPL-2.0
# Compile the Vulkan variants of the shared OpenGL / Vulkan scene shaders.
set -euo pipefail
cd "$(dirname "$0")/../apps/desktop/shaders"
for stage in vert frag; do
  {
    echo '#version 450'
    cat "scene.$stage"
  } |
    glslc -O -fshader-stage="$stage" -o "scene.$stage.spv" -
done
