# SPDX-License-Identifier: MPL-2.0
"""Exercise the local MCP transport with generated files only."""

import json
import subprocess
import sys
import tempfile
from pathlib import Path


def check_routes(tool, root):
    path = "Test.Altis/mission.sqm"
    before = (root / path).read_bytes()
    assert json.loads(tool("attributes", path=path))["year"] == 2035
    fields = json.loads(tool("attributes", path=path, id=0, contains="isPlayer"))
    assert fields["fields"] == [
        {"path": "Attributes/isPlayer", "numeric": True, "value": "1"}
    ], fields
    assert json.loads(tool("routes", path=path))["groups"] == [
        {"id": 1, "members": 1, "waypoints": 0}
    ]
    args = {"path": path, "group_id": 1, "east": 120, "north": 240, "elevation": 3}
    tool("edit_waypoint", **args, output="wp.sqm", speed="FULL")
    args["path"] = "wp.sqm"
    tool("edit_waypoint", **args, output="wp2.sqm", type="Cycle")
    edit = {"path": "wp2.sqm", "group_id": 1, "id": 2}
    tool("edit_waypoint", **edit, output="wp3.sqm", type="Hold", combat="SAFE")
    page = json.loads(tool("routes", path="wp3.sqm", group_id=1, limit=1))
    assert page["total"] == 2
    assert page["waypoints"] == [
        {"id": 2, "type": "Hold", "speed": "FULL", "combat": "SAFE", "formation": ""}
    ], page
    last = json.loads(tool("routes", path="wp3.sqm", group_id=1, offset=1))
    assert last["waypoints"][0]["type"] == "Cycle"
    first = json.loads(tool("routes", path="wp.sqm", group_id=1))
    assert first["waypoints"][0]["type"] == "Move"
    for changes in [
        {},
        {"id": 0, "type": "Move"},
        {"id": -1, "type": "Move"},
        {"group_id": 0, "type": "Hold"},
        {"type": 'Move"; init="bad'},
        {"formation": "X" * 65},
        {"east": 4, "type": "Hold"},
    ]:
        tool("edit_waypoint", True, output="blocked.sqm", **(edit | changes))
    tool("edit_waypoint", True, **edit, output=path, type="Hold")
    tool("edit_waypoint", True, **edit, output="escape/new.sqm", type="Hold")
    tool("edit_waypoint", True, **edit, output="new.sqf", type="Hold")
    tool("routes", True, path=path, group_id=2)
    tool("attributes", True, path=path, id=-1)
    assert not (root / "blocked.sqm").exists()
    assert (root / path).read_bytes() == before


def run(root, *options):
    command = [sys.argv[1], "mcp", "--root", str(root), *options]
    with subprocess.Popen(
        command, stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True
    ) as child:

        def request(i, method, params):
            child.stdin.write(
                json.dumps(
                    {"jsonrpc": "2.0", "id": i, "method": method, "params": params}
                )
                + "\n"
            )
            child.stdin.flush()
            line = child.stdout.readline()
            result = json.loads(line)
            assert result["id"] == i, result
            return result

        def tool(tool_name, error=False, **arguments):
            result = request(
                17, "tools/call", {"name": tool_name, "arguments": arguments}
            )["result"]
            assert result["isError"] == error, result
            return result["content"][0]["text"]

        assert (
            request("hi", "initialize", {"protocolVersion": "2025-06-18"})["result"][
                "protocolVersion"
            ]
            == "2025-06-18"
        )
        child.stdin.write('{"jsonrpc":"2.0","method":"notifications/initialized"}\n')
        desc = request(1, "tools/list", {})["result"]["tools"]
        names = {t["name"] for t in desc}
        assert {"routes", "attributes"} <= names
        assert ("edit_waypoint" in names) == ("--write" in options)
        assert ("write_text" in names) == ("--write" in options)
        assert ("map" in names) == ("--addons" in options)
        for t in desc:
            schema = t["inputSchema"]
            assert set(schema["required"]) <= schema["properties"].keys()
        if "--write" not in options:
            assert "error" in request(
                2, "tools/call", {"name": "write_text", "arguments": {}}
            )
        else:
            tool("create_project", kind="mission", name="Test")
            tool("create_project", kind="mod", name="Mod")
            tool("create_project", kind="terrain", name="Island")

            assert "Test.Altis/" in json.loads(tool("workspace"))["entries"]
            assert "prefix" in tool(
                "read_text", path="Mod/.hemtt/project.toml", contains="prefix"
            )
            tool("write_text", output="test.sqf", text='hint "first";\nhint "last";')
            tool(
                "write_text",
                path="test.sqf",
                output="changed.sqf",
                find="first",
                text="edited",
            )
            assert "edited" in tool("read_text", path="changed.sqf")
            tool("write_text", True, output="test.sqf", text="overwrite")
            assert "first" in tool("read_text", path="test.sqf", limit=1)
            tool(
                "edit_mission",
                path="Test.Altis/mission.sqm",
                output="a.sqm",
                east=100,
                elevation=1,
                north=100,
                **{"class": "Land_BarrelEmpty_F"},
            )
            tool(
                "edit_mission",
                path="a.sqm",
                output="b.sqm",
                id=2,
                east=105.75,
                elevation=1,
                north=220,
            )
            row = json.loads(
                tool("mission", path="b.sqm", east=106, north=220, radius=1)
            )["points"][0]
            assert row["position"] == [105.75, 1, 220], row
            assert (
                json.loads(
                    tool("mission", path="a.sqm", east=106, north=220, radius=1)
                )["total"]
                == 0
            )
            check_routes(tool, root)
            tool("write_text", True, output="../test.sqf", text="invalid")
            tool("write_text", True, output="escape/new.sqf", text="invalid")
            tool("read_text", True, path="escape/outside.sqf")
            tool("read_text", True, path="test.sqf", limit=51)
            tool("read_text", True, path="/etc/passwd")
            if "--addons" in options:
                for name in ["B_Soldier_SL_F", "B_MRAP_01_F"]:
                    entries = json.loads(
                        tool("classes", group="CfgVehicles", contains=name)
                    )["entries"]
                    assert any(e["name"] == name for e in entries), entries
                result = json.loads(
                    tool("map", east=3893, north=13562, radius=20, limit=2)
                )
                assert result["objects"]["total"] > 0 and 10 < result["height"] < 20
        child.stdin.close()
        assert child.wait(timeout=5) == 0


with tempfile.TemporaryDirectory() as tmp:
    root = Path(tmp) / "work area"
    root.mkdir()
    (root / "escape").symlink_to(Path(tmp), target_is_directory=True)
    (Path(tmp) / "outside.sqf").write_text("outside")
    run(root)
    run(root, "--write", *sys.argv[2:])
    assert not (Path(tmp) / "new.sqf").exists()
    assert not (Path(tmp) / "new.sqm").exists()
