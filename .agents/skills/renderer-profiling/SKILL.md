---
name: renderer-profiling
description: Measure changes to Altis loading, object culling, scene lighting, texture caches or desktop redraw costs.
---

Build with `make linux`. Use `A3WB_PROFILE=1 bash scripts/test-altis.sh "/path/to/Arma 3/Addons"` on the baseline and candidate in the same environment. The mounted input stays read-only.

Compare cold, stationary and moving frames separately. Record wall time, CPU time, resident memory, cache size and object counts. Repeat runs before claiming a speedup. Look for work that scales with the whole island when only the viewport changes. Check camera, texture, resolution and placement invalidation. Review materials, foliage silhouettes, shadow edges, coastline seams, depth picking and the minimap.

Keep metrics in memory until the test finishes. Never write a capture every frame. Include the test command, CPU and display backend with results. See [testing](../../../docs/testing.md).
