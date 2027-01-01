# Workbench MCP server

Run `a3wb mcp --root <workspace>` as a local stdio process. It reads one JSON-RPC request per line. The server opens no network listener and runs no project code. It reads files on disk, so export unsaved changes before querying them.

For a client that accepts an `mcpServers` configuration, adjust the executable and workspace paths.

```json
{
  "mcpServers": {
    "a3-workbench": {
      "command": "/opt/a3-workbench/a3wb",
      "args": ["mcp", "--root", "/home/me/arma-projects"]
    }
  }
}
```

Use a dedicated workspace. Model clients may send tool results to a remote service. Keep credentials and unrelated files outside that directory.

## Queries

| Tool | Arguments | Result |
| --- | --- | --- |
| `workspace` | Optional `path` | Entries from one directory, up to 4,096 scanned |
| `read_text` | `path`, optional `contains` | Numbered UTF-8 source lines with a 360-byte preview per line |
| `mission` | `path`, optional `contains`, `east`, `north`, `radius` | Positioned entities in text or binary SQM, with IDs, classes and labels |
| `classes` | Optional `contains`, `group` | Installed class names, configuration groups and archives |
| `map` | `east`, `north`, optional `radius`, `contains` | Altis height at the southwest grid sample and nearby static objects |

Add `--addons "/path/to/Arma 3/Addons"` to enable `classes` and `map`. Each index loads on first use and stays in memory until the process exits. The server reads local game data and returns metadata only. Use `a3wb wiki` separately for the offline scripting reference.

Queries accept `offset` and `limit`. The default is 20 results and the maximum is 50. Offsets count matching rows from zero, except for `read_text`, where the offset counts source lines to skip. Text and model filters use literal, case-sensitive substrings. Class search ignores case. Spatial queries take metres, with a default radius of 50 and a maximum of 2,000. Position arrays use east, elevation, north.

For example, query `classes` with `{"group":"CfgVehicles","contains":"mrap","limit":5}`. To inspect a mission region, call `mission` with `{"path":"Demo.Altis/mission.sqm","east":3893,"north":13562,"radius":100}`.

## Creating files

Add `--write` only when you want the client to create projects or files. Existing destinations are refused. Review generated code before building a project or loading it in Arma.

| Tool | Arguments | Behaviour |
| --- | --- | --- |
| `create_project` | `kind`, `name` | Creates a mission, mod or terrain project under the workspace root |
| `write_text` | `output`, `text` | Creates a source file. Pass `path` and `find` to replace one unique literal match in a new copy |
| `edit_mission` | `path`, `output`, `east`, `elevation`, `north`, either `id` or `class` | Moves an existing entity by ID or places a static prop in a new SQM copy |

A typical edit uses `{"path":"Demo.Altis/mission.sqm","output":"Demo.Altis/review.sqm","class":"Land_BarrelEmpty_F","east":3893,"elevation":16,"north":13562}`. Inspect the output with `mission` before using it. Insertion requires a supported Eden v54 document and does not infer addon dependencies.

Use workspace-relative paths with forward slashes. Absolute paths, parent traversal and hidden components other than `.hemtt` are rejected. File operations use directory-relative handles. The input limit is 256 KiB per request, 32 MiB per SQM file and 2 MiB per source file. Supported source extensions are `.sqf`, `.hpp`, `.cpp`, `.ext`, `.cfg`, `.toml`, `.txt`, `.md`, `.csv`, `.xml`, `.rvmat`, `.json` and `.sqfcfg`.
