// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/project"
import "core:fmt"

run_project :: proc(args: []string) -> int {
	usage :: "Usage: a3wb new <mission|mod|terrain> <name> <parent-folder> [--world ID]"
	if len(args) == 1 && args[0] == "--help" {fmt.println(usage); return 0}
	world := "Altis"
	if len(args) == 5 &&
	   args[0] == "mission" &&
	   args[3] ==
		   "--world" {world = args[4]} else if len(args) != 3 {fmt.eprintln(usage); return 2}
	kind: project.Kind
	switch args[0] {
	case "mission":
		kind = .Mission
	case "mod":
		kind = .Mod
	case "terrain":
		kind = .Terrain
	case:
		fmt.eprintln(usage); return 2
	}
	path, reason := project.create(kind, args[1], args[2], world)
	if reason != "" {fmt.eprintln("a3wb:", reason); return 1}
	fmt.println(path)
	return 0
}
