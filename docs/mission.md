# Mission editor

Open `mission.sqm` with Ctrl+O or drop its folder on the window. The editor
reads text and binary Eden v54 missions. Coordinates are in metres. North
is at the top of the map.

| Action | Control |
| --- | --- |
| Create a blank SQM | Ctrl+N |
| Place a unit, object or trigger | P, choose an entry, then click the map or terrain |
| Remove a placement from this session | Delete |
| Appearance and graphics | Ctrl+Comma |
| Find an entity by class, type or ID | Ctrl+F |
| Cycle through overlapping entities | Tab |
| Select or move a point | Q or W, then left drag |
| Add or remove an entity from the selection | Ctrl+click or Shift+click |
| Select a soldier's group | Shift+A |
| Group with the last selected soldier | Ctrl+G |
| Split selected soldiers into separate groups | Ctrl+Shift+G |
| Add or remove a synchronization link | Ctrl+I with two entities selected |
| Rotate clockwise or counterclockwise by 15° | R or Shift+R |
| Toggle snapping or cycle spacing | G or Shift+G |
| Cancel a drag or coordinate edit | Esc |
| Move one metre or ten metres | Arrow key or Shift+Arrow key |
| Enter a coordinate | Click a value in the inspector, type and press Enter |
| Copy, paste at cursor or duplicate with an offset | Ctrl+C, Ctrl+V or Ctrl+D |
| Copy east, north and elevation | Ctrl+Shift+C |
| Search and edit attributes | Enter or double-click an entity row |
| Edit a group route | Shift+P |
| Date, time and weather | Ctrl+E |
| Local terrain preview | F5, Esc to exit |
| Create a project | Ctrl+Shift+N |
| Undo or redo | Ctrl+Z or Ctrl+Y |
| Save a numbered SQM copy | Ctrl+S |
| Pan or zoom | Middle drag or wheel |
| Frame selection or fit all | F or Home |
| Switch between map, terrain and split views | 1, 2 or 3 |
| Recall a saved layout | Alt+1 through Alt+4 |
| Hide or restore both panels | Space |
| Find commands | Ctrl+K |
| Change theme | Ctrl+T |
| Increase, decrease or reset UI scale | Ctrl+Plus, Ctrl+Minus or Ctrl+0 |
| Show the quick start panel | F1 |

To change the defaults above, open **View / Keyboard shortcuts** or the **Keys** tab in Preferences. Press Ctrl+F to search by command, menu or key. Click a row or press Enter on the first match, then press the new shortcut. Use Backspace to unbind a command or Esc to cancel. If another command owns the key, clear that binding first. Changes are saved immediately. The reset icon beside a changed command restores its default. Click **Restore defaults** twice on this tab to reset all mission shortcuts.

Mission shortcuts use physical keys with optional Ctrl and Shift. The editor reserves navigation keys, Alt combinations, layout slots and commands labeled **Global**. Text fields and other editors keep their own shortcuts.

Drag the **Entities** or **Inspector** header across the viewport to switch sides. Use its upper-right button to open a separate window. Close that window to return the panel, or use **Tools / Dock all panels**. Click or drag the minimap to jump the camera. It stays in the main window when you detach the Inspector.

Open **View / Saved layouts** to store a workspace. Choose **Save as** in one of four slots, type a name and press Enter. Esc cancels. Each slot remembers panel sides, detached state, widths and visibility, the view mode, the grid and the minimap. Loading a layout keeps your selection. If terrain is unavailable, the layout opens in map view. The reset button restores just that slot.

Drag either panel divider to resize it. Click or drag the overview to recenter the visible views. The outline shows the map viewport. A camera icon shows the 3D viewpoint and the lines show the horizontal field of view. Panels collapse at narrow widths. UI scale adjusts in 25%
steps up to 200% within the available space. Workbench saves display preferences on exit. Ctrl+K searches command names,
categories and shortcuts. Use Up and Down to navigate results and Enter to run.

Preferences include five themes, accent color, scale, terrain detail, map filtering,
grid opacity, marker size and minimap visibility. Restart to apply a renderer
change. Auto tries Vulkan through SDL GPU, then OpenGL 3.3 and software. If the scene pipeline fails after startup, the editor switches to software for that world. Check **Scene renderer** in Graphics to see which path is active. An explicit
`SDL_RENDER_DRIVER` environment setting takes priority.

## Creating missions

Press Ctrl+Shift+N and choose **Mission**. Enter the project name, then press Tab to edit **World ID**. Use the terrain's class name, such as `Tanoa`, `Enoch` or `ChernarusRedux`. The current island is prefilled when you start from another mission.

Altis uses the playable airfield template. Other worlds start empty so you can choose a safe spawn on the map. Add a player in Eden before launching. The CLI accepts the same ID.

```sh
a3wb new mission Patrol ./missions --world ChernarusRedux
```

For a blank document use Ctrl+N in an empty mission directory such as `Training.Altis`. Save the
initial file as `mission.sqm`. Press P and search for a class or display name.
Blank documents contain no playable unit. Placeable items include NATO, CSAT and AAF riflemen, static props
and a circular 50 m trigger with empty attributes. The editor can display
rectangle and ellipse outlines when both dimensions are known. Use Attributes to edit available trigger fields. Workbench does not execute mission scripts or infer all addon dependencies.

```sh
a3wb new-mission fresh.sqm
a3wb place fresh.sqm Land_Cargo20_blue_F 1250 20 750 props.sqm
a3wb place props.sqm EmptyDetectorAreaR50 1300 21 770 zone.sqm
```

### Formations and connections

Ctrl-click in the entity list, map or terrain view. The Inspector shows the count and the last selection is the active entity. Press W and drag a selected entity to move the formation. R rotates selected objects around their shared center. For a single object, R changes its heading in place. Use Ctrl+Z to undo the whole move, turn or group change.

To join a squad, select the soldiers to move, then Ctrl-click a member of the destination squad and press Ctrl+G. Use a text mission with soldiers on the same side. Keep a member in any group with routes or links. Export and reopen pending waypoint edits before regrouping. For a binary mission, save an unbinarized copy in Eden first.

For [Eden synchronization](https://community.bistudio.com/wiki/Eden_Editor:_Connecting), select two endpoints and press Ctrl+I. Select either endpoint to inspect its connections on the 2D map. Repeat with the same pair to remove the link. This edits Sync records in text and binary missions. Trigger ownership and random starts are separate connection types. Check the effect in Eden because the linked systems determine what happens at runtime.

Select a soldier, press Enter and search for **Stance**. Choose Auto, Stand, Crouch or Prone and apply the change. The editor saves `Attributes/unitPos`. The 3D preview uses static poses and omits equipped weapons.

### Entity density

Choose **Tools / Entity density heatmap** or search for “density” with Ctrl+K. The 2D map counts mission entities in square cells. **Smooth** blends the colors around cell centers. Choose **Cells** to see the exact boundaries. Both modes use the same counts for **Peak** and **Here**. In split view the other pane stays in 3D. Click the layer name to filter by outliner section. The ruler switches between automatic sizing and fixed widths from 10 to 500 m. Use a fixed size to compare areas at different zoom levels. Hover to read the cell count or choose **Peak** to center on a busiest cell.

### Installed units and objects

Set the Arma 3 game folder, then open Preferences and choose Mods. Select installed Workshop items or local `@mod` folders. Use **Add folder** for another library. Include dependencies and choose **Apply mods**. Workbench remembers up to 32 folders. Paths in `A3WB_MODS` are additional mounts.

The picker reads local PNG or PAA artwork from the mod folder. A letter identifies packs without a usable image.

Press **P** and search by name or classname. Public classes with models appear as indexing finishes. Workbench reads local assets without running mod scripts. The preview uses the base model and may omit equipment or alternate textures. Enable the same mods in the game and check mission addon dependencies before sharing. The selection only changes the editor's asset library.

### Placing units indoors

When placing infantry, move the cursor over a roof to reveal the room below. Hold **Alt** for rooftop placement. **Shift** targets terrain. The opening follows the pointer and closes when placement ends. It requires Vulkan or OpenGL.

On Vulkan or OpenGL, Ctrl + right-click a building to hide its roof and upper floors. Hold Ctrl and scroll to adjust the cut height in half-metre steps. The cut affects picking and shadows for that instance. Ctrl + right-click again to close it. Models without interior geometry have no rooms to reveal.

In 3D, press P, choose a rifleman and click a visible floor, landing or roof. Move the camera inside to target a room below the roof. Hold Shift to target terrain through the building. If snapping would move a unit off the visible surface, turn snapping off with G. Each new rifleman gets a separate group on the appropriate side. Adding a rifleman does not assign a player slot.

Placement needs a version 54 document with a consistent item count,
numbered items and an ID provider. Edit and save on copies until verified in Eden.

## Installed worlds

Choose your Arma 3 folder in setup, or set `A3WB_ADDONS` to its Addons directory. Workbench reads the suffix of the mission folder, so `Patrol.Enoch/mission.sqm` opens Livonia. It checks world records and local CfgWorlds aliases in the game, DLC and the same Steam library's Workshop content for Arma 3.

For a separate mod library, set `A3WB_WORLDS` to a Workshop root, mod folder, Addons directory or a matching PBO or WRP. This location is searched first. You can also drop the terrain PBO, loose WRP or mod folder on an open non-Altis mission. Use the exact PBO when you have multiple versions. To load models and textures from other packs, set `A3WB_MODS` to a semicolon-separated list of their mod or Addons folders. The Flatpak needs permission to read those locations.

The editor reads square OPRW 24 and 25 worlds and raw 8WVR elevations up to 8192 samples per side. The map, minimap, 3D terrain, object placement and brush share the world dimensions. By default, placement over water uses sea level and the inspector reports seabed elevation.

- With complete satellite layers, zooming in loads higher resolution tiles around the camera. Other worlds use shaded relief from their elevations.
- At close range, buildings can show interior surfaces from the most detailed visual mesh. Separate furniture models and door animations may be missing. Tree detail decreases with distance to keep nearby buildings and distant vegetation visible.
- Missing models, unsupported object records or absent dependency packs can leave scenery incomplete. Loose WRPs provide terrain without static scenery.
- If the terrain is unavailable, the coordinate grid remains usable. Workbench checks the checksum on CPRS-compressed WRP entries and limits both stored and decoded sizes to 256 MiB. Protected archives and other world formats are unsupported.

### Camera and scenery

Use **View / Underwater view** to inspect the seabed. Zoom in to descend. Placement follows the seabed in this mode. Toggle it off to return to the water surface. The sediment texture is an approximation.

Use **View / Toggle nearby grass** to hide or show installed grass models. Workbench reads the terrain surface and clutter definitions to choose models, spacing and scale. Exact positions can differ from the game. No grass is drawn when the surface or model cannot be resolved.

Choose **View / Next submerged structure** to visit wrecks, piers and other structures recorded in the world. The command searches for model origins more than two metres below sea level and visits wrecks first.

Zoom in to inspect buildings. At short distances, orbit down to bring the camera to eye level. Right-drag to move through walls. The preview has no collision detection.

Drag in the terrain view to orbit, right drag to pan and scroll to change
distance. In split view each camera navigates independently. Selecting a
point in either view updates the inspector. Use W to drag on either surface. A terrain drag preserves the initial height above the surface. The terrain view draws position markers over the terrain.
Use **Ctrl+E** to preview mission time and weather. The GPU view estimates the sunlight direction from the date and clock at a fixed Mediterranean latitude. Changes update the shadows, sky, clouds and visibility. Apply the changes to keep them in the document. Software preview uses a simpler color overlay.

The character preview uses an approximate unarmed stance and a generic head. It does not simulate animations or equipped weapons. The Jets expansion supplies the Black Wasp and the 19 hull and island sections of the USS Freedom. Dynamic equipment and scripted ship features may be absent.

For a wider view, open **Preferences / Graphics** and set **Object distance** to **4 km** or **6 km**. These GPU settings reserve space for distant buildings, bridges, towers and other landmarks. Beyond 1.2 km the extended settings draw selected structures at low detail. Software scenery stops at 2.5 km. Mission objects use a separate budget and request simpler meshes beyond 80 m. When available, the current mesh stays visible while the next one loads.

On Vulkan and OpenGL, compatible worlds supply road lines, widths and textures for the local terrain tiles. Workbench also masks grass on paved surfaces. Distant terrain uses satellite imagery. Elevated roads still require separate bridge models.

In **Preferences / Graphics**, choose **Adaptive** or **Strong** anti-aliasing to soften jagged edges. Adaptive requests 2× MSAA and Strong requests 4× on hardware. The driver can limit the sample count. Software uses an edge filter. Both paths leave labels and controls sharp. Close views use local terrain material masks and diffuse textures when available. Texture scale and layer blending are approximate.

At close range the editor reads static objects from the world file and looks up their models and textures in local PBOs. Missing materials may use a flat color. Vulkan and OpenGL draw the terrain and models with depth testing, mipmaps, directional light and filtered shadow maps. The software renderer remains available. Lighting, surface materials and shadows approximate the game. Installed CfgVehicles entries supply static character and vehicle models. Uniforms with a head proxy use a generic face. The preview does not animate characters, resolve their complete loadouts or run the game simulation.

## Editing a scenario

Use Scenario to switch between Mission, Intro and the two endings. Opening a missing section creates it in memory. Export a numbered copy to keep the edits. Switching sections resets the active undo stack.

Select a group member and press Shift+P. Pick a group, add stops on the map, then select a stop to change its type, speed, combat state or formation. The route overlay shows additions until the exported copy is reopened. Press Esc to leave the tool. Adding routes requires an existing Eden group.

Use Enter to search nested fields, including arrays and inventory. Structural IDs and position fields are protected. Use the inspector for coordinates. Review names, player slots, references and initialization code after duplicating an entity. Undo covers moves and placements. Export a copy before making larger attribute or environment changes.

Open the visual SQF editor from Edit. Search 58 nodes with Ctrl+F or expand a category in the sidebar. Conditions and loops insert a matching end block. Use Otherwise for an alternate path. Drag the canvas to pan. Drag a node to change its position or connect an output to another node to change the execution order. Auto layout restores spacing. Choose clients, server or all machines and review the generated source. The editor validates block structure and parameters before export. Graphs hold up to 128 nodes.

With a mission open, press Ctrl+Shift+S to save an editable draft beside the mission. Each save creates a new file such as `sequence.a3graph` or `sequence-2.a3graph`. Incomplete blocks are allowed. Each parameter fits on one line of up to 1,024 bytes. Ctrl+O in the graph editor restores nodes, positions, pan, execution target and script name. To discard unsaved edits, press Ctrl+Shift+D twice.

Ctrl+S exports a separate SQF script. Export does not save the graph or run the script.

Run `a3wb graph sequence.a3graph` to print the same SQF in a terminal. An incomplete graph exits with status 1 and sends the diagnostic to standard error. Check the exit status before using the output in a build.

## Terrain brushes

Choose **Edit / Sculpt terrain** after loading a world. Click either view to raise, lower, flatten or smooth the surface. Ctrl+Z removes the last stroke. Ctrl+S creates a separate numbered terrain script. Esc closes the tool and discards the temporary height changes. Keep the script if you want to apply them in game. The source WRP is always read-only.

The script uses [setTerrainHeight](https://community.bistudio.com/wiki/setTerrainHeight) on the server with object adjustment enabled. Review changes before use. Extreme height changes can break terrain visibility and movement. The engine stores multiplayer updates for joining players and does not persist the edits in saved games.

## Launching

**Eden** passes the original mission.sqm to the editor. **Play** uses an installed single-player scenario in the configured game's Missions directory. Both require a clean document matching the file on disk. To run an exported copy, prepare a separate scenario folder with that copy named mission.sqm. Workbench never replaces the original. A HEMTT project has a separate Play button for the local build.

Choose **Scenario / Quick play with mod** to skip the intro and briefing and launch the installed scenario with a local addon. Select the mod directory containing `addons` or a HEMTT project with a completed build. On Proton, Steam needs access to the folder.

Only build and run projects you trust. HEMTT hooks and mission scripts can execute code. These integrations require Steam and a local installation. The sandboxed Flatpak cannot start a host Steam process directly.

The outliner uses English display names from local language archives when
available. Player status comes from mission metadata. Character recognition
also uses common class prefixes. Find entities by their label, role, class or
ID. The inspector retains the class and shows a local editor preview when
one is available. Third-party classes can fall back to a simplified class name.

## Saving

Workbench creates `mission-edit-1.sqm`, then `mission-edit-2.sqm` and so on.
It checks for external changes to the source before exporting. It never
replaces the original. Moving on the map
preserves the stored elevation. Simulation and live
Eden synchronization are pending. Check the exported file in a separate
copy of the mission folder before using it in game.

### External changes

If Eden saves while you work, choose **File > Review external edits**.
Workbench keeps local moves and preselects changes made only on disk.
When the same entity moved differently in both files, select **Workbench**
or **Disk** for that row. Hover over the name for the original coordinates.
Use the mouse wheel or Page Up and Page Down to review longer lists.

**Save merged copy** checks the disk version again and writes
`mission-merged-1.sqm` beside the source. Your open document, undo history
and unsaved status stay as they were. Open the copy separately to continue
with the merged version.

The comparison covers positioned entities in the Mission section of text
and binary SQM files. It uses unique IDs and checks the entity kind and
class. One side must be reproducible from the original using position edits
alone. The other side supplies the rest of the document, including other
chapters. If both versions contain additional edits, the format changed,
or an original entity is missing, use **File > Save local snapshot** to
keep your work in `mission-local-1.sqm` for manual comparison.

For scripts, keep the original as a common base. Run the command without
choices first. It writes a new file if all moves agree or are independent.
For conflicts it lists the IDs and exits without writing. Repeat with one
choice per unresolved ID. Existing output files are protected.

```sh
a3wb merge base.sqm local.sqm eden.sqm combined.sqm
a3wb merge base.sqm local.sqm eden.sqm combined.sqm --local 7 --disk 18
```

## Mission commands

List positioned entities in a text or binary mission. Each line is a JSON
object. Coordinates are in metres, ordered east, elevation, north.

```sh
a3wb entities mission.sqm
```

```json
{"id":7,"kind":"Object","object_type":"Example_Scout","position":[100,2,150]}
```

Move entity 7 and write a new mission file in the original format.

```sh
a3wb move-entity mission.sqm 7 120 2 170 moved.sqm
```

Both commands require unique nonnegative IDs on positioned entities.
The destination must be a new `.sqm` file. Missing targets and invalid
coordinates fail before writing. Binary coordinates can round to single
precision. Edits use the values stored in the mission file.

For text missions, use `move-waypoint` to restrict the edit to a waypoint.

```sh
a3wb move-waypoint mission.sqm 42 1250 20 750 edited.sqm
```

The destination must not exist. Use a copy of your mission folder for Eden
testing. Check the route, connections and attributes before replacing any
original files. Input is limited to 32 MiB.

## Reader limits

`core/mission` checks a subset of Eden's text `mission.sqm` format and moves
an existing waypoint in memory. It never opens or writes files.

- `mission.validate(source)` returns a `mission.Error`. Success is `.None`.
- `mission.move_waypoint(source, id, position)` accepts a numeric entity ID
  and a `[3]f64` in file order (east, elevation, north). The result is a
  string and an error. On success, the caller owns the string and must
  release it with `delete`, even when the position did not change. An error
  returns an empty string. Never save that result.

The reader follows `Mission`, `Entities` and numbered `Item` classes through
layers and groups. It requires distinct nonnegative entity IDs, quoted
`dataType` values and a direct `position[]` triple for each waypoint.
It accepts UTF-8 with an optional BOM, doubled quotes, multiline string expressions, decimal
numbers, arrays and comments. Only numeric tokens with changed values are
replaced. Other fields, links, comments and line endings stay byte-identical.

Binary missions, preprocessor directives, class inheritance, expressions
and nesting deeper than 128 levels are outside this subset. Validation
checks the supported syntax and IDs, not addon availability, link targets
or gameplay. It has been tested on synthetic text, not in Eden.

Run `odin test core/mission` in the build container. For integration testing,
edit a copy of an original mission, inspect the diff and reopen it in Eden.
Check the waypoint, its group and synchronization links before saving again.
