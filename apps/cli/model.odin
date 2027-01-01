// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/model"
import "core:fmt"

run_model :: proc(args: []string) -> int {
	if len(args) == 1 && args[0] == "--help" {
		fmt.println(
			"Usage: a3wb model <source.obj|source.fbx> <new.p3d> [--texture <path.paa>] [--material <path.rvmat>]",
		)
		fmt.println(
			"                  [--slot-texture <name=path.paa>] [--slot-material <name=path.rvmat>]",
		)
		fmt.println(
			"Repeat slot options for each imported material name. Unspecified fields use the global defaults.",
		)
		fmt.println("Uses Blender to create an editable MLOD with one visual LOD.")
		return 0
	}
	options, valid := model.parse(args)
	if !valid {
		fmt.eprintln(
			"Expected OBJ or FBX input, a new P3D path and optional addon-relative material paths. See a3wb model --help.",
		)
		return 2
	}
	status, message := model.convert(options)
	if message != "" {fmt.eprintln("a3wb:", message)}
	return status
}
