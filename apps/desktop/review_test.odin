// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/history"
import "../../core/input"
import "core:fmt"
import "core:os"
import "core:testing"

@(test)
external_edits :: proc(t: ^testing.T) {
	root, err := os.make_directory_temp("", "review-", context.temp_allocator)
	if err != nil {testing.expect(t, false); return}
	defer os.remove_all(root)
	path := fmt.tprintf("%s/mission.sqm", root)
	one := fmt.tprintf("%s/mission-merged-1.sqm", root)
	two := fmt.tprintf("%s/mission-merged-2.sqm", root)
	base :: `class Mission {class Entities {class Item0 {id=2;dataType="Object";position[]={1,2,3};};};};`
	disk :: `class Mission {class Entities {class Item0 {id=2;dataType="Object";position[]={7,2,3};};};};`
	v: Preview
	defer destroy_preview(&v)
	testing.expect(t, os.write_entire_file(path, transmute([]u8)string(base)) == nil)
	if !open_map(&v, path) {testing.expect(t, false); return}
	m := &v.scene
	start := m.points[0].position
	m.points[0].position.x = 5
	history.remember(&m.history, {0, start, m.points[0].position})
	begin_review(&v)
	testing.expect(t, !v.review.active)
	testing.expect(t, os.write_entire_file(path, transmute([]u8)string(disk)) == nil)
	begin_review(&v)
	testing.expect(t, v.review.active && v.review.pending == 1)
	export_review(&v)
	testing.expect(t, !os.exists(one))
	review_action(&v, .Review_Local, 0)
	testing.expect(t, os.write_entire_file(path, []u8{0}) == nil)
	export_review(&v)
	testing.expect(t, !v.review.active && !os.exists(one))
	recover_local(&v)
	snapshot := fmt.tprintf("%s/mission-local-1.sqm", root)
	testing.expect(t, os.write_entire_file(path, transmute([]u8)string(disk)) == nil)
	begin_review(&v)
	review_action(&v, .Review_Local, 0)
	export_review(&v)
	begin_review(&v)
	review_action(&v, .Review_External, 0)
	export_review(&v)
	encoded, ok := encode_map(m)
	defer delete(encoded)
	testing.expect(t, ok && map_dirty(m^) && m.history.cursor == 1)
	for file, i in ([]string{path, one, two, snapshot}) {
		data, valid := input.read(file, 4096)
		defer delete(data)
		testing.expect(t, valid && string(data) == (encoded if i % 2 == 1 else disk))
	}
}
