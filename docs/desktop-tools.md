# Desktop tools

Open **Tools** in the mission editor or press Ctrl+K to find a command.

| Shortcut | Action |
| --- | --- |
| Ctrl+B | Browse project files. Double-click a folder or supported file. Ctrl+C copies its path. |
| Ctrl+L | Search class names by name, config section or source archive. Enter copies the exact class name. |
| Ctrl+J | Toggle the session console. Filter by severity and copy the filtered log. |
| F12 | Save the current editor frame as a numbered PNG before the notification appears. |
| Shift+F12 | Open the screenshots directory in Workbench preferences storage. |

Select your game folder before searching for classes. Try `CfgVehicles mrap` to narrow the results. Workbench reads up to 192 MiB of installed config data and indexes up to 65,536 definitions across 16 sections. The index excludes arbitrary Workshop load orders and nested subclasses. Restart after installing new game files.

Map icons use the local game archives for supported units, vehicles, markers, flags, triggers and waypoints. Unsupported types keep a fallback symbol. No textures are downloaded.

The console holds the last 512 messages in memory. Choose **Log to file** in the console to save the buffered editor messages and record new ones in a numbered file under the preferences folder in `logs/`. Imported RPT lines are excluded. Logging stops at 16 MiB, when you choose **Stop log**, or when the application closes. Review files for private paths before sharing. Build output remains in the project window. The tray menu can raise or quit Workbench on desktops that support it.

## Animation sequencer

Choose a target such as `player` or a mission variable. Add stance presets or enter an animation class. Select a clip to change its duration, move it earlier or later, or switch between queued and immediate playback.

Press Space to preview timing or drag the playhead. The pose guide is schematic. Timing controls the delay between SQF commands. Actual motion depends on Arma's animation states. Loop applies only to the preview.

Copy the SQF or export a numbered `animation-N.sqf` beside an open mission. Run it in a scheduled context on the machine where the unit is local. Export does not change mission startup scripts.

## Face painter

Choose a local reference, or drop your own square PNG, JPEG or PAA texture onto the painter. Adjust radius and opacity, mirror brush strokes, erase or undo. A game reference exports only the transparent paint layer. A custom base can be exported with the paint as a 512-pixel square PNG or JPEG. Existing files are preserved.

## Model import

Drop an OBJ or FBX on the main editor. OBJ can be previewed directly. To convert, review the output path and optional addon-relative PAA and RVMAT references, then start [Blender conversion](models.md). The result is an editable static P3D with one visual LOD. The importer does not generate collision geometry or a rig.

## Game reports

Choose **Tools / Follow game report** or drop an Arma `.rpt` file on the editor. The console starts at the last 64 KiB and follows changes even when the panel is hidden. Select a message to see nearby lines. Error counts refer to matching lines, so a multiline SQF error can count more than once. **Stop report** ends polling. Review copied text for local paths or player details before sharing it.
