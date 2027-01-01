# Mission map

Open a mission directory or its `mission.sqm` file in the desktop app.
Drag empty space to pan, scroll to zoom at the pointer and double-click
to fit all positions. Click a point for its ID and coordinates. Press Tab
to cycle through overlapping entities. The inset shows the visible area.

The read-only grid uses metres, with north at the top. Markers are green,
triggers purple, waypoints gold and other entities blue. Entities without
coordinates are omitted. The map uses positions in the file and has no
terrain layer or simulation of scripted changes. Text and binary Eden v54
missions are supported within the reader limits below.

# Text mission editing

Create a separate copy with a new position for waypoint 42. Coordinates use
file order in metres, east, elevation, north.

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
