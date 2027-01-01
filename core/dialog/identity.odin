// SPDX-License-Identifier: MPL-2.0
package dialog

import "core:strconv"
import "core:strings"

Default_Name :: "A3WB_Dialog"
Default_IDD :: 7100

// Empty storage represents the original v1 defaults. This keeps zero-value
// layouts usable and restoring either default clears its dirty state.
display_name :: proc(doc: ^Layout) -> string {
	if doc.name_length == 0 {return Default_Name}
	return string(doc.name[:doc.name_length])
}

display_id :: proc(doc: ^Layout) -> int {
	return Default_IDD if doc.idd == 0 else doc.idd
}

valid_name :: proc(name: string) -> bool {
	if len(name) == 0 || len(name) > 48 {return false}
	for c, i in name {
		if c >= 'a' && c <= 'z' || c >= 'A' && c <= 'Z' || c == '_' {continue}
		if i == 0 || c < '0' || c > '9' {return false}
	}
	for reserved in ([]string{"class", "import", "delete", "RscText", "RscEdit", "RscButton"}) {
		if strings.equal_fold(name, reserved) {return false}
	}
	return true
}

set_display_name :: proc(doc: ^Layout, name: string) -> bool {
	if !valid_name(name) {return false}
	buffer: [48]u8
	copy(buffer[:], name)
	doc.name = buffer
	doc.name_length = len(name)
	if name == Default_Name {doc.name = {}; doc.name_length = 0}
	return true
}

parse_id :: proc(text: string) -> (int, bool) {
	if len(text) == 0 || len(text) > 9 {return 0, false}
	for c in text {if c < '0' || c > '9' {return 0, false}}
	n, ok := strconv.parse_int(text, 10)
	return n, ok && n > 0
}

set_display_id :: proc(doc: ^Layout, text: string) -> bool {
	id, ok := parse_id(text)
	if !ok {return false}
	doc.idd = 0 if id == Default_IDD else id
	return true
}

set_control_id :: proc(doc: ^Layout, index: int, text: string) -> bool {
	id, ok := parse_id(text)
	if !ok || index < 0 || index >= doc.count || id < 1000 || id > 99999 {return false}
	for i in 0 ..< doc.count {if i != index && doc.items[i].id == id {return false}}
	doc.items[index].id = id
	return true
}

// Check in-memory layouts at each write boundary too, including layouts
// assembled directly by callers that did not use the file parser.
validation_error :: proc(doc: ^Layout) -> string {
	if doc.name_length < 0 ||
	   doc.name_length > len(doc.name) ||
	   !valid_name(display_name(doc)) {return "Invalid display class."}
	if doc.idd < 0 || doc.idd > 999999999 {return "Invalid display ID."}
	if doc.count < 0 || doc.count > len(doc.items) {return "Invalid control count."}
	for i in 0 ..< doc.count {
		w := doc.items[i]
		if w.id < 1000 || w.id > 99999 {return "Control IDs must be between 1000 and 99999."}
		for j in 0 ..< i {if doc.items[j].id == w.id {return "Duplicate control ID. Assign each control a unique IDC."}}
		if int(w.kind) < 0 ||
		   int(w.kind) > int(Kind.Edit) ||
		   w.x < 0 ||
		   w.y < 0 ||
		   w.w < 4 ||
		   w.h < 2 ||
		   w.w > Width ||
		   w.h > Height ||
		   w.x > Width - w.w ||
		   w.y > Height - w.h {return "Invalid control type or bounds."}
		sample: Widget
		if w.length < 0 ||
		   w.length > len(w.caption) ||
		   !set_label(&sample, label(&w)) {return "Invalid caption."}
	}
	return ""
}
