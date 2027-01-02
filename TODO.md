# A3 Workbench release checklist

The first public release requires a complete mission workflow on installed worlds, addon development, runtime debugging and automated multiplayer tests. Each checked item describes a verified result. An open item can include partial implementation. Link evidence when changing its status.

## 0. Development environment

- [x] Build the Odin desktop and CLI in Podman. Cross-compile Windows x86-64. Exercise format, lint, size limits, synthetic tests, Blender and local Nuclei checks with `make verify`.
- [ ] Pass protected branch checks, including CodeQL, for the candidate. Merge a reviewed PR to `master`. Verify a skipped unchanged nightly, an immutable release, SHA256 checksums and signed provenance on downloaded artifacts.

## 1. Compatibility [#3](https://github.com/a3-workbench/workbench/issues/3)

- [x] Load local Altis terrain, model geometry and game icons. Measure cold, stationary and orbit frames with picking checks.
- [x] Build a local PBO with HEMTT and start a generated single-player scenario via Steam on Proton. Verify player locality, addon detection and simulation progress in the game report.
- [x] [Round-trip a formation](apps/desktop/formation_test.odin) with rotation, grouping and synchronization. Check cancellation and undo.
- [ ] Verify [stances and connections](docs/mission.md#formations-and-connections) in Eden. Add binary regrouping and animated weapon poses.
- [ ] Compare three surveyed landmarks, material orientation and heights with Eden. Exercise a binary and text waypoint round trip in Eden, including links, nested layers and unknown fields.
- [x] Exercise [detached panel selection and close](apps/desktop/docks_test.odin) on X11 and Wayland. Verify the camera responds to minimap jumps with either panel detached.
- [ ] Verify detached views, Steam library access and report access under Flatpak. Verify real clients and a dedicated server in an isolated test network.

## 2. Workspace [#4](https://github.com/a3-workbench/workbench/issues/4)

- [x] Detect missions, standalone addons and HEMTT projects. Preserve existing files on export. Query and edit copies through the [MCP server](docs/mcp.md).
- [ ] Combine project roots and mod collections. Share command IDs, revisions, undo and structured job diagnostics across the GUI, CLI and API. Test stale external edits and recovery after interrupted saves.

## 3. Desktop [#5](https://github.com/a3-workbench/workbench/issues/5)

- [x] Exercise split map and terrain views, the command palette, class search and numbered PNG capture.
- [x] Save and recall four named [layouts](docs/mission.md) with panel sizes, visibility, map mode, grid and minimap. Check [damaged settings](apps/desktop/layouts_test.odin) and [keyboard recall](apps/desktop/map_smoke.odin).
- [x] Reassign mission commands and reject conflicting or reserved shortcuts. [Test default mappings, swaps and corrupt overrides](apps/desktop/shortcuts_test.odin).
- [ ] Persist docked and detached panels. Support independent cameras, linked selection, per-display scaling and user fonts. Recover off-screen panels after monitor removal.
- [ ] Test first-run detection, the guided tutorial and reset controls at minimum size, high DPI and in each theme.

## 4. Addons and assets [#6](https://github.com/a3-workbench/workbench/issues/6)

- [x] Format, check and compile a sample SQF function to SQFC in a PBO. Import static OBJ and FBX fixtures and reopen editable MLOD exports.
- [ ] Test build cancellation, source navigation, RVMAT and config editing, external editor reload and failed conversion recovery. Verify signed publishing separately from manifest generation.
- [ ] [#23](https://github.com/a3-workbench/workbench/issues/23) Check channel isolation, mip navigation, resizing, undo, normal maps, transparency and dirty-file protection.
- [ ] [#24](https://github.com/a3-workbench/workbench/issues/24) Verify mirrored meshes, per-slot materials, UVs and shading in Object Builder. Separate collision and visual LODs.
- [ ] [#25](https://github.com/a3-workbench/workbench/issues/25) Check multiple displays, ID conflicts, safe zones, focus, keyboard input and exported mission imports in Arma.
- [ ] Verify rigged animation and RTM playback. Compare custom face textures and audio exports in game.

## 5. Mission editor [#7](https://github.com/a3-workbench/workbench/issues/7)

- [x] Render, edit, reopen and compare disposable copies of 17 missions, including Dynamic Bulwarks.
- [ ] Verify linked entity creation, groups, all waypoint controls, triggers, weather, time, intro and outro in Eden and in game.
- [x] Review external position edits by ID and export a separate merged mission. Exercise both conflict choices on 17 disposable mission copies, including Dynamic Bulwarks. Test stale input, local recovery and exclusive export in [desktop tests](apps/desktop/review_test.odin).
- [ ] Verify a live Eden save during editing. Compare independent structural and attribute changes across versions.
- [x] Load the installed Stratis map and elevations. Check [map bounds, minimap and surface sampling](apps/desktop/island_test.odin) under SDL software rendering.
- [x] [Load installed and Workshop worlds](scripts/test-worlds.sh) in 2D and 3D. Tested 39 distinct local terrain names through the software renderer, including Tanoa, Enoch, Malden, CUP worlds and Chernarus Redux. Confirmed centre-ray picks and elevation-based fallback.
- [x] Render terrain and instanced models using [Vulkan and OpenGL](apps/desktop/gpu.odin) with software compatibility. Profile camera orbits and pans in Kavala.
- [x] Stream models, terrain imagery and nearby materials in the background. [Measure visible frame pacing](docs/testing.md#visible-frame-pacing) during orbit, zoom and pan.
- [x] Verify [building cutaways and floor picking](apps/desktop/gpu_profile_test.odin) in Kavala on Vulkan and OpenGL. Check layered plaster and floor textures.
- [x] Select installed mods in Preferences and browse their public classes. Verify [unit model access](core/library/mods_test.odin) with CUP Units and RHSUSAF.
- [ ] Validate exported modded groups in Eden, audit missing addon dependencies and compare equipment against game loadouts.
- [x] Check [placed units, vehicles and cargo](apps/desktop/gpu_actors_test.odin) at two distances on Vulkan and OpenGL. Read local Altis road geometry and materials. Add a [mission density overlay](apps/desktop/heatmap.odin).
- [x] Check [day and night lighting and indoor placement](apps/desktop/daylight_test.odin) on Vulkan and OpenGL. Load [USS Freedom and Jets assets](apps/desktop/carrier_test.odin) locally.
- [ ] Validate shadows against game captures, add equipment and animated crew poses, and compare terrain mask conventions across mod worlds.
- [ ] Profile abrupt camera jumps between street level and aerial views. Compare road junctions, bridge decks and distant silhouettes with Eden on several worlds.
- [ ] Reduce first-frame GPU setup time and streaming memory use. Profile native Windows and large Workshop worlds. Compare mod terrain imagery and placement with Eden. Test foliage, vehicle and character rendering, view distance and quality controls.
- [x] [Save and reopen graph revisions](apps/desktop/script_files_test.odin) with node positions, pan and execution target. Protect unsaved changes when opening a different graph.
- [x] [Compile a client graph with a branch, loop and delay](scripts/test-hemtt.sh) through the CLI and HEMTT. Check for SQFC in the PBO and reject unfinished graphs.
- [x] [Run a generated client condition, timed loop and scheduled script on Altis](docs/testing.md#steam-single-player-check).
- [ ] Verify graph execution locality and scheduling on a dedicated server, headless client and connected players.

## 6. Runtime and API [#8](https://github.com/a3-workbench/workbench/issues/8)

- [ ] Connect a development-only companion addon to explicitly selected instances. Evaluate watches, run SQF, profile script costs, reload supported code and explain restarts. Reject stale revisions and recover from disconnects.
- [ ] Publish versioned JSON-RPC schemas, a plugin SDK and examples. Test cancellation, permissions, result limits and bridge access from MCP.

## 7. Automated acceptance [#9](https://github.com/a3-workbench/workbench/issues/9)

- [x] [Run the single-player test through Steam on Proton](scripts/mission_probe.py) with explicit launch consent and per-run assertions. Cover failure, timeout and cleanup in [isolated tests](quality/test_probe_session.py).
- [ ] Run a dedicated server, headless AI owner, connected player and late joiner on Windows and Proton. Assert ownership transfer, replicated state, disconnects and reconnection. Preserve per-instance results and timings.

## 8. Release qualification [#10](https://github.com/a3-workbench/workbench/issues/10)

- [ ] Resolve permissions for external rendering of installed game assets, format readers and publication of editor screenshots with Bohemia or qualified counsel. Review [notices](LEGAL.md), corresponding source and third-party licenses before release.

- [x] Build and checksum Linux and Windows portable archives, AppImage, Flatpak and NSIS. Compare extracted Flatpak and NSIS executables with the builds. Run software smoke tests under X11 and Wayland.
- [x] [Install the Windows build in a disposable Proton prefix](scripts/verify-nsis.sh), compare payloads, check shortcuts, run the editor, reinstall and remove it while retaining a local file.
- [x] [Mount the AppImage via FUSE](scripts/verify-linux-packages.sh) and run mission and texture smoke tests. Verify the Flatpak can read the selected mission, cannot write it and cannot read its private sibling.
- [ ] Install in clean profiles. Verify desktop entries, tray, portal permissions, Steam launch, native Windows upgrade, uninstall and portable settings. Test signing and recovery.
- [ ] Refresh four WebP screenshots after release qualification. Publish the single-file GitHub Pages site last.

## After release [#11](https://github.com/a3-workbench/workbench/issues/11)

- [ ] Author a small island with elevation, roads, materials and vegetation. Export source 8WVR, compile with Bohemia tools and verify stable references in Eden.
- [ ] Qualify engine-specific breakpoint and stepping support against supported game builds.
