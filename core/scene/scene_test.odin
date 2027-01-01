// SPDX-License-Identifier: MPL-2.0
package scene

import "../mission"
import "core:fmt"
import "core:os"
import "core:strings"
import "core:testing"

TEXT :: `class Mission {
 class Entities {
  class Item0 { dataType="Waypoint"; id=7; position[]={1,2,3}; };
  class Item1 { dataType="Object"; id=8; type="Scout";
   class PositionInfo { position[]={0, /* altitude */ 1, 2}; };
  };
 };
};`

// Synthetic Eden version 54 mission with one waypoint and integer coordinates.
END :: "\x93\x00\x00\x00"
BINARY ::
	"\x00raP\x00\x00\x00\x00\x08\x00\x00\x00" +
	END +
	"\x00\x02\x01\x02version\x00\x36\x00\x00\x00" +
	"\x00Mission\x00\x31\x00\x00\x00" +
	END +
	"\x00\x01\x00Entities\x00\x45\x00\x00\x00" +
	END +
	"\x00\x01\x00Item0\x00\x56\x00\x00\x00" +
	END +
	"\x00\x03\x01\x00dataType\x00Waypoint\x00" +
	"\x01\x02id\x00\x07\x00\x00\x00\x02position\x00\x03" +
	"\x02\x01\x00\x00\x00\x02\x02\x00\x00\x00\x02\x03\x00\x00\x00" +
	END +
	"\x00\x00\x00\x00"

@(test)
position_round_trip :: proc(t: ^testing.T) {
	for source in ([]string{TEXT, BINARY}) {
		points, err := read(source)
		defer delete(points)
		testing.expect_value(t, err, .None)
		if len(points) == 0 {testing.expect(t, false); return}
		testing.expect_value(
			t,
			points[0],
			mission.Entity{id = 7, kind = "Waypoint", position = {1, 2, 3}},
		)
		same, noop := serialize(source, points[:])
		testing.expect_value(t, noop, .None)
		testing.expect_value(t, same, source)
		if noop == .None {delete(same)}
		points[0].position = {-20.2, 3.5, 42}
		edited, status := serialize(source, points[:])
		testing.expect_value(t, status, .None)
		if status != .None {return}
		defer delete(edited)
		testing.expect_value(t, is_binary(edited), is_binary(source))
		if !is_binary(source) {testing.expect(t, strings.contains(edited, "/* altitude */"))}
		again, read_err := read(edited)
		defer delete(again)
		testing.expect_value(t, read_err, .None)
		if len(again) == 0 {testing.expect(t, false); return}
		testing.expect_value(t, again[0].position[2], 42.0)
		testing.expect_value(t, again[0].position[1], 3.5)
	}
}

@(test)
reject_invalid_scene :: proc(t: ^testing.T) {
	for source in ([]string{"", "\x00raP", "class Mission {"}) {
		result, status := read(source)
		testing.expect(t, result == nil && status == .Invalid_Source)
	}
	points, err := read(TEXT)
	defer delete(points)
	testing.expect_value(t, err, .None)
	if len(points) != 2 {return}
	testing.expect_value(t, check_edit(TEXT, points[:1]), .Metadata_Mismatch)
	original := points[1]
	points[1].id = 33
	testing.expect_value(t, check_edit(TEXT, points[:]), .Metadata_Mismatch)
	points[1] = original
	points[1].object_type = "Other"
	testing.expect_value(t, check_edit(TEXT, points[:]), .Metadata_Mismatch)
	points[1] = original
	points[1].kind = "Marker"
	testing.expect_value(t, check_edit(TEXT, points[:]), .Metadata_Mismatch)
	points[1] = original
	points[1].position[0] = 1e99
	testing.expect_value(t, check_edit(TEXT, points[:]), .Invalid_Position)
	points[1].position[0] = transmute(f64)u64(0x7ff8_0000_0000_0000)
	testing.expect_value(t, check_edit(TEXT, points[:]), .Invalid_Position)
}

@(test)
export_preserves_existing_copy :: proc(t: ^testing.T) {
	dir, err := os.mkdir_temp("", "scene-*", context.allocator)
	testing.expect(t, err == nil)
	if err != nil {return}
	defer delete(dir)
	defer _ = os.remove_all(dir)
	path := fmt.tprintf("%s/mission.SQM", dir)
	points, status := read(TEXT)
	defer delete(points)
	testing.expect_value(t, status, .None)
	if len(points) != 2 {return}
	testing.expect_value(t, export_copy("wrong.ext", TEXT, points[:]), .Invalid_Path)
	testing.expect_value(t, export_copy(path, TEXT, points[:1]), .Metadata_Mismatch)
	testing.expect(t, !os.exists(path))
	testing.expect_value(t, export_copy(path, TEXT, points[:]), .None)
	points[0].position[0] = 5
	testing.expect_value(t, export_copy(path, TEXT, points[:]), .Exists)
	bytes, read_err := os.read_entire_file(path, context.allocator)
	defer delete(bytes)
	testing.expect(t, read_err == nil && string(bytes) == TEXT)
}
