// SPDX-License-Identifier: MPL-2.0
package scene

import "core:strings"
import "core:testing"

@(test)
diverging_positions :: proc(t: ^testing.T) {
	for source in ([]string{TEXT, BINARY}) {
		points, _ := read(source)
		defer delete(points)
		points[0].position.x = 41
		local, _ := serialize(source, points[:])
		defer delete(local)
		points[0].position.x = 42
		disk, _ := serialize(source, points[:])
		defer delete(disk)
		plan, reason := review(source, local, disk)
		defer close_review(&plan)
		testing.expect_value(t, reason, "")
		if len(plan.moves) != 1 {testing.expect(t, false); return}
		_, blocked := merge_review(&plan)
		testing.expect_value(t, blocked, .Metadata_Mismatch)
		for choice in ([]Choice{.Disk, .Local}) {
			plan.moves[0].choice = choice
			output, err := merge_review(&plan)
			defer delete(output)
			testing.expect_value(t, err, .None)
			testing.expect_value(t, output, disk if choice == .Disk else local)
		}
		same, why := review(source, local, local)
		defer close_review(&same)
		testing.expect_value(t, why, "")
		testing.expect_value(t, len(same.moves), 0)
	}
}

@(test)
preserve_other_fields :: proc(t: ^testing.T) {
	points, _ := read(TEXT)
	defer delete(points)
	points[0].position.y = 42
	first, _ := serialize(TEXT, points[:])
	defer delete(first)
	points[0].position.y = 2
	points[1].position.z = 99
	second, _ := serialize(TEXT, points[:])
	defer delete(second)
	points[0].position.y = 42
	both, _ := serialize(TEXT, points[:])
	defer delete(both)
	extra :: "\nclass Intro {custom[]={17,18};};"
	for external in ([]bool{true, false}) {
		local :=
			first if external else strings.concatenate({second, extra}, context.temp_allocator)
		disk := strings.concatenate({second, extra}, context.temp_allocator) if external else first
		plan, why := review(TEXT, local, disk)
		defer close_review(&plan)
		testing.expect_value(t, why, "")
		testing.expect_value(t, plan.external_metadata, external)
		if len(plan.moves) != 1 {testing.expect(t, false); return}
		testing.expect_value(t, plan.moves[0].choice, .Disk)
		out, err := merge_review(&plan)
		defer delete(out)
		testing.expect_value(t, err, .None)
		testing.expect_value(t, out, strings.concatenate({both, extra}, context.temp_allocator))
	}
}

@(test)
reject_ambiguous_merge :: proc(t: ^testing.T) {
	duplicate, _ := strings.replace_all(TEXT, "id=8", "id=7", context.temp_allocator)
	replaced, _ := strings.replace_all(TEXT, "Scout", "Tank", context.temp_allocator)
	for disk in ([]string{BINARY, "class Mission {", duplicate, replaced}) {
		result, reason := review(TEXT, TEXT, disk)
		defer close_review(&result)
		testing.expect(t, reason != "")
	}
	result, why := review(TEXT, TEXT + "// local\n", TEXT + "// disk\n")
	defer close_review(&result)
	testing.expect(t, why != "")
}
