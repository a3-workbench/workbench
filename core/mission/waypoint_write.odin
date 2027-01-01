// SPDX-License-Identifier: MPL-2.0
package mission

import "core:fmt"
import "core:strconv"
import "core:strings"

waypoint_text :: proc(change: Route_Change, id, index: int) -> string {
	b := strings.builder_make()
	defer strings.builder_destroy(&b)
	fmt.sbprintf(&b, "\nclass Item%d {{ dataType=\"Waypoint\"; position[]={{", index)
	for v, i in change.position {
		buf: [64]u8
		number_text, ok := strconv.write_float(buf[:], v, 'g', -1, 64, {})
		if !ok {return ""}
		if i > 0 {strings.write_string(&b, ",")}
		strings.write_string(&b, number_text)
	}
	fmt.sbprintf(&b, "}; class Effects {{ }; id=%d;", id)
	for key, i in Waypoint_Keys {if change.values[i] == "" {continue}; fmt.sbprintf(&b, " %s=\"%s\";", key, change.values[i])}
	strings.write_string(&b, " };\n")
	return strings.clone(strings.to_string(b))
}

with_waypoint :: proc(source: string, change: Route_Change) -> (string, bool) {
	nodes, ok := text_routes(source)
	defer delete(nodes)
	if !ok {return "", false}
	target, valid := route_target(nodes[:], change)
	if !valid {return "", false}
	edits: [dynamic]Route_Patch
	defer delete(edits)
	if change.id < 0 {
		layout, err := plan_insert(source)
		if err != .None {return "", false}
		item := waypoint_text(change, layout.next, target.count)
		defer delete(item)
		if item == "" {return "", false}
		for t, i in ([2]Token{layout.provider, target.items}) {
			number_value := layout.next + 1 if i == 0 else target.count + 1
			append(
				&edits,
				Route_Patch{t.start, t.start + len(t.text), fmt.tprintf("%d", number_value)},
			)
		}
		append(&edits, Route_Patch{target.body_end, target.body_end, item})
		output := patch_routes(source, edits[:])
		return output, output != ""
	}
	for val, i in change.values {
		if val == target.values[i] {continue}
		t := target.fields[i]
		if t.start != 0 {
			append(&edits, Route_Patch{t.start, t.start + len(t.text), val})
		} else {
			field := fmt.tprintf(" %s=\"%s\";", Waypoint_Keys[i], val)
			append(&edits, Route_Patch{target.close, target.close, field})
		}
	}
	output := patch_routes(source, edits[:])
	return output, output != ""
}
