// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/input"
import "../../core/scene"
import "core:fmt"
import "core:strconv"

merge_usage :: "a3wb merge <base.sqm> <local.sqm> <disk.sqm> <new.sqm> [--local ID | --disk ID]..."

merge_mission :: proc(args: []string) -> int {
	if len(args) < 4 || len(args) % 2 != 0 {fmt.eprintln(merge_usage); return 2}
	data: [3][]u8
	defer {for bytes in data {delete(bytes)}}
	for &bytes, i in data {
		ok: bool
		bytes, ok = input.read(args[i], 32 << 20)
		if !ok {fmt.eprintln("Cannot read mission", args[i]); return 1}
	}
	plan, reason := scene.review(string(data[0]), string(data[1]), string(data[2]))
	if reason != "" {fmt.eprintln(reason); return 1}
	defer scene.close_review(&plan)
	indices := make(map[int]int)
	defer delete(indices)
	for m, i in plan.moves {indices[plan.points[m.index].id] = i}
	for i := 4; i < len(args); i += 2 {
		name := args[i + 1]
		n: int
		id, ok := strconv.parse_int(name, 10, &n)
		at, found := indices[id]
		if !ok || len(name) != n || !found {
			fmt.eprintln("Expected an external move ID listed once.", name)
			return 2
		}
		delete_key(&indices, id)
		switch args[i] {
		case "--local":
			plan.moves[at].choice = .Local
		case "--disk":
			plan.moves[at].choice = .Disk
		case:
			fmt.eprintln(merge_usage); return 2
		}
	}
	pending := false
	for m in plan.moves {
		if m.choice != .Pending {continue}
		pending = true
		id := plan.points[m.index].id
		fmt.eprintf(
			"Entity %d moved in both files. Choose --local %d %v or --disk %d %v\n",
			id,
			id,
			m.local,
			id,
			m.disk,
		)
	}
	if pending {return 1}
	out, status := scene.merge_review(&plan)
	if status != .None {fmt.eprintln("Cannot verify merged mission."); return 1}
	defer delete(out)
	if err := scene.write_copy(args[3], out); err != .None {
		fmt.eprintln("Cannot create merged copy.", err)
		return 1
	}
	return 0
}
