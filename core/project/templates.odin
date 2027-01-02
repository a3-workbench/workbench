// SPDX-License-Identifier: MPL-2.0
package project

import "../mission"
import "core:fmt"
import "core:os"
import "core:strings"

@(private)
write :: proc(root, file, source: string) -> bool {
	f, err := os.open(fmt.tprintf("%s/%s", root, file), {.Write, .Create, .Excl})
	if err != nil {return false}
	n, problem := os.write(f, transmute([]u8)source)
	closed := os.close(f)
	return n == len(source) && problem == nil && closed == nil
}

@(private)
starter_mission :: #load("starter.sqm", string)

mission_files :: proc(root, name, world: string) -> bool {
	source := starter_mission if strings.equal_fold(world, "Altis") else mission.new_document()
	return(
		write(root, "mission.sqm", source) &&
		write(root, "description.ext", fmt.tprintf("onLoadName = \"%s\";\n", name)) &&
		write(root, "init.sqf", "// Shared mission initialization.\n") &&
		write(root, "initServer.sqf", "// Server initialization.\n") &&
		write(root, "initPlayerLocal.sqf", `params ["_player", "_didJIP"];
`) \
	)
}

TOML :: `name = "%s"
prefix = "%s"
mainprefix = "x"

[version]
major = 0
minor = 1
patch = 0
git_hash = 0
`

PATCH :: `class CfgPatches
{
    class %s_main
    {
        units[] = {};
        weapons[] = {};
        requiredVersion = 2.18;
        requiredAddons[] = {};
    };
};
`

@(private)
addon_files :: proc(root, name: string, terrain: bool) -> bool {
	prefix := strings.to_lower(name, context.temp_allocator)
	main := fmt.tprintf("%s/addons/main", root)
	if os.make_directory(fmt.tprintf("%s/.hemtt", root)) != nil ||
	   os.make_directory_all(main) != nil {return false}
	patch, _ := strings.replace_all(PATCH, "%s", prefix, context.temp_allocator)
	if !write(root, ".hemtt/project.toml", fmt.tprintf(TOML, name, prefix)) ||
	   !write(root, ".gitignore", ".hemttout/\n*.hemttprivatekey\n*.biprivatekey\n") ||
	   !write(main, "$PBOPREFIX$", fmt.tprintf(`x\%s\addons\main`, prefix)) ||
	   !write(main, "config.cpp", patch) {return false}
	return !terrain || terrain_files(root, prefix)
}

// A GIS-compatible elevation grid, ready to import into Terrain Builder.
// World registration stays outside the addon until its WRP exists.
@(private)
terrain_files :: proc(root, prefix: string) -> bool {
	source := fmt.tprintf("%s/source", root)
	if os.make_directory(source) != nil {return false}
	header :: "ncols 512\nnrows 512\nxllcorner 200000\nyllcorner 0\ncellsize 5\nNODATA_value -9999\n"
	data := make([]u8, len(header) + 2 * 512 * 512)
	defer delete(data)
	copy(data, header)
	for i in 0 ..< 512 * 512 {
		data[len(header) + 2 * i] = '1'
		data[len(header) + 2 * i + 1] = '\n' if i % 512 == 511 else ' '
	}
	return(
		write(source, "heightmap.asc", string(data)) &&
		write(root, "README.md", fmt.tprintf(TERRAIN_GUIDE, prefix, prefix, prefix)) \
	)
}

TERRAIN_GUIDE :: `# Terrain source

Import source/heightmap.asc into Terrain Builder as a 512 by 512 grid at 5 metres per cell. The southwest corner is 200000 east and 0 north. The starting surface is one metre above sea level.

Create satellite and surface layers, configure materials and generate layers, then export addons/main/%s.wrp with Bohemia's terrain tools. Register the world in addons/main/config.cpp using the virtual path x\%s\addons\main\%s.wrp and configure CfgWorldList.

HEMTT builds the addon scaffold. The terrain requires a compiled WRP and world configuration before it can load in game.
`
