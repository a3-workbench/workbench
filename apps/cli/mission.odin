// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/input"
import "../../core/mission"
import "../../core/rap"
import "core:fmt"
import "core:os"
import "core:strconv"
import "core:strings"

// Arguments are source, waypoint ID, east, elevation, north, destination.
move_waypoint :: proc(args: []string) -> int {
	consumed: int
	id, valid := strconv.parse_int(args[1], 10, &consumed)
	if !valid || consumed != len(args[1]) || id < 0 {
		fmt.eprintln("Expected a non-negative waypoint ID.")
		return 2
	}
	position: [3]f64
	for &value, i in position {
		arg := args[i + 2]
		value, valid = strconv.parse_f64(arg, &consumed)
		if !valid || consumed != len(arg) {
			fmt.eprintln("Invalid coordinate:", arg)
			return 2
		}
	}

	source, ok := input.read(args[0], 32 << 20)
	if !ok {
		fmt.eprintln("Cannot read mission. Input limit is 32 MiB.")
		return 1
	}
	defer delete(source)
	updated, err := mission.move_waypoint(string(source), id, position)
	if err != .None {
		fmt.eprintln("Waypoint edit failed:", err)
		return 1
	}
	defer delete(updated)
	if mission.validate(updated) != .None {
		fmt.eprintln("Edited mission failed validation.")
		return 1
	}

	output, open_err := os.open(args[5], {.Write, .Create, .Excl})
	if open_err != nil {
		fmt.eprintln("Choose a new, writable output path:", args[5])
		return 1
	}
	n, write_err := os.write_string(output, updated)
	close_err := os.close(output)
	if n != len(updated) || write_err != nil || close_err != nil {
		fmt.eprintln("Incomplete output. Check available storage:", args[5])
		return 1
	}
	return 0
}

inspect_mission :: proc(path: string) -> int {
	data, ok := input.read(path, 32 << 20)
	if !ok {
		fmt.eprintln("Cannot read mission. Input limit is 32 MiB.")
		return 1
	}
	defer delete(data)
	source := string(data)
	if strings.has_prefix(source, "\x00raP") {
		summary, err := rap.inspect(source)
		if err != .None {
			fmt.eprintln("Binary mission:", err)
			return 1
		}
		fmt.printf("Binary mission v%d (read only)\n", summary.version)
		fmt.printf(
			"Classes: %d\nEntities: %d\nWaypoints: %d\n",
			summary.classes,
			summary.entities,
			summary.waypoints,
		)
		return 0
	}
	if err := mission.validate(source); err != .None {
		fmt.eprintln("Text mission:", err)
		return 1
	}
	fmt.println("Text mission")
	return 0
}
