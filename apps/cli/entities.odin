// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/input"
import "../../core/mission"
import "../../core/scene"
import "core:encoding/json"
import "core:fmt"
import "core:os"
import "core:strconv"

// Validate before writing a single line, including for binary SQM files where
// position records can share an ID. Neither command can disambiguate them.
read_entities :: proc(path: string) -> ([]u8, [dynamic]mission.Entity, bool) {
	data, ok := input.read(path, 32 << 20)
	if !ok {
		fmt.eprintln("Cannot read mission. Input limit is 32 MiB.")
		return nil, nil, false
	}
	points, err := scene.read(string(data))
	if err != .None {
		fmt.eprintln("Cannot parse mission. Check syntax and duplicate IDs.")
		delete(data)
		return nil, nil, false
	}
	ids: map[int]bool
	defer delete(ids)
	for point in points {
		if point.id < 0 || ids[point.id] {
			fmt.eprintln("Positioned entities must have distinct, non-negative IDs.")
			delete(points)
			delete(data)
			return nil, nil, false
		}
		ids[point.id] = true
	}
	return data, points, true
}

list_entities :: proc(path: string) -> int {
	data, points, ok := read_entities(path)
	if !ok {return 1}
	defer delete(data)
	defer delete(points)
	for point in points {
		// Keep the stable CLI shape independent of optional editor metadata.
		record := struct {
			id:                int,
			kind, object_type: string,
			position:          [3]f64,
		}{point.id, point.kind, point.object_type, point.position}
		line, err := json.marshal(record)
		if err != nil {
			fmt.eprintln("Cannot encode entity", point.id)
			return 1
		}
		defer delete(line)
		n, write_err := os.write(os.stdout, line)
		if write_err != nil || n != len(line) {return 1}
		count, newline_err := os.write_string(os.stdout, "\n")
		if newline_err != nil || count != 1 {return 1}
	}
	return 0
}

move_entity :: proc(args: []string) -> int {
	consumed: int
	id, valid := strconv.parse_int(args[1], 10, &consumed)
	if !valid || consumed != len(args[1]) || id < 0 || id > 0x7fff_ffff {
		fmt.eprintln("Expected a non-negative entity ID.")
		return 2
	}
	position: [3]f64
	for &value, i in position {
		arg := args[i + 2]
		value, valid = mission.number(arg)
		if !valid {
			fmt.eprintln("Invalid coordinate:", arg)
			return 2
		}
	}
	data, points, ok := read_entities(args[0])
	if !ok {return 1}
	defer delete(data)
	defer delete(points)
	for &point in points {
		if point.id != id {continue}
		point.position = position
		err := scene.export_copy(args[5], string(data), points[:])
		if err != .None {
			fmt.eprintln("Cannot save mission copy:", err)
			return 1
		}
		return 0
	}
	fmt.eprintln("No positioned entity with ID", id)
	return 1
}

new_mission :: proc(path: string) -> int {
	err := scene.export_copy(path, mission.new_document(), nil)
	if err != .None {fmt.eprintln("Cannot create mission:", err); return 1}
	return 0
}

place_entity :: proc(args: []string) -> int {
	pos: [3]f64
	for &value, i in pos {
		ok: bool
		value, ok = mission.number(args[2 + i])
		if !ok {fmt.eprintln("Invalid coordinate."); return 2}
	}
	data, ok := input.read(args[0], 32 << 20)
	if !ok {fmt.eprintln("Cannot read mission."); return 1}
	defer delete(data)
	source := string(data)
	id, valid := scene.next_id(source)
	if !valid {fmt.eprintln("Cannot allocate a new entity ID in this mission."); return 1}
	points, err := scene.read(source)
	if err != .None {fmt.eprintln("Cannot parse mission."); return 1}
	defer delete(points)
	original_count := len(points)
	append(
		&points,
		mission.Entity {
			id = id,
			kind = "Trigger" if args[1] == "EmptyDetectorAreaR50" else "Object",
			object_type = args[1],
			position = pos,
		},
	)
	status := scene.export_copy(args[5], source, points[:], original_count)
	if status != .None {fmt.eprintln("Could not add object:", status); return 1}
	fmt.println(id)
	return 0
}
