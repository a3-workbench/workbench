# Mission editor

Open `mission.sqm` with Ctrl+O or drop its folder on the window. The editor
reads text and binary Eden v54 missions. Coordinates are in metres. North
is at the top of the map.

| Action | Control |
| --- | --- |
| Create a blank SQM | Ctrl+N |
| Place an object or trigger | P, choose an entry, then click the map or terrain |
| Remove a placement from this session | Delete |
| Appearance and graphics | Ctrl+Comma |
| Find an entity by class, type or ID | Ctrl+F |
| Cycle through overlapping entities | Tab |
| Select or move a point | Q or W, then left drag |
| Snap a drag to metres | G |
| Cancel a drag or coordinate edit | Esc |
| Move one metre or ten metres | Arrow key or Shift+Arrow key |
| Enter a coordinate | Click a value in the inspector, type and press Enter |
| Copy east, north and elevation | Ctrl+C |
| Undo or redo | Ctrl+Z or Ctrl+Y |
| Save a numbered SQM copy | Ctrl+S |
| Pan or zoom | Middle drag or wheel |
| Frame selection or fit all | F or Home |
| Switch between map, terrain and split views | 1, 2 or 3 |
| Hide or restore both panels | Space |
| Find commands | Ctrl+K |
| Change theme | Ctrl+T |
| Increase, decrease or reset UI scale | Ctrl+Plus, Ctrl+Minus or Ctrl+0 |
| Show the quick start panel | F1 |

Drag either panel divider to resize it. Click or drag the overview to recenter the visible views. The outline shows the map viewport. A camera icon shows the 3D viewpoint and the lines show the horizontal field of view. Panels collapse at narrow widths. UI scale adjusts in 25%
steps up to 200% within the available space. Workbench saves display preferences on exit. Ctrl+K searches command names,
categories and shortcuts. Use Up and Down to navigate results and Enter to run.

Preferences include five themes, accent color, scale, terrain detail, map filtering,
grid opacity, marker size and minimap visibility. Restart to apply a renderer
change. Auto requests SDL Vulkan, OpenGL and software in order. An explicit
`SDL_RENDER_DRIVER` environment setting takes priority.

## Creating missions

Use Ctrl+N in an empty mission directory such as `Training.Altis`. Save the
initial file as `mission.sqm`. Press P and search for a class or display name.
New missions contain no playable unit. Placeable items include static props
and a circular 50 m trigger with empty attributes. The editor can display
rectangle and ellipse outlines when both dimensions are known. It does
not edit activation rules, run scripts or infer addon dependencies.

```sh
a3wb new-mission fresh.sqm
a3wb place fresh.sqm Land_Cargo20_blue_F 1250 20 750 props.sqm
a3wb place props.sqm EmptyDetectorAreaR50 1300 21 770 zone.sqm
```

Placement needs a version 54 document with a consistent item count,
numbered items and an ID provider. Edit and save on copies until verified in Eden.

## Altis terrain

Drop your installed Arma 3 `Addons` folder into the mission window or set
`A3WB_ADDONS` to its absolute path before starting Workbench. Open the
mission from a directory whose name ends in `.Altis`. Other worlds use
the coordinate grid.

The terrain view reads the local satellite texture archives and the elevation
grid in `map_altis.pbo`. The editor shades water using the elevation data.
Drag in the terrain view to orbit, right drag to pan and scroll to change
distance. In split view each camera navigates independently. Selecting a
point in either view updates the inspector. Use W to drag on either surface. A terrain drag preserves the initial height above the surface. The terrain view draws position markers over the terrain.
Buildings, vegetation, character models and marker occlusion are pending.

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
