// SPDX-License-Identifier: MPL-2.0
package mission

import "core:fmt"
import "core:strings"
import "core:unicode/utf8"

Attribute :: struct {
	path, value: string,
	numeric:     bool,
}

destroy_attributes :: proc(fields: []Attribute) {
	for field in fields {
		delete(field.path)
		delete(field.value)
	}
	delete(fields)
}

Attribute_Span :: struct {
	start, end: int,
	kind:       u8,
}

Attribute_List :: struct {
	data:   [dynamic]Attribute,
	seen:   map[string]bool,
	bytes:  int,
	target: string,
	match:  Attribute_Span,
	index:  int,
	found:  bool,
}

release_attributes :: proc(list: ^Attribute_List) {
	for field in list.data {
		delete(field.path)
		delete(field.value)
	}
	delete(list.data)
	delete(list.seen)
}

take_attributes :: proc(list: ^Attribute_List) -> []Attribute {
	out := make([]Attribute, len(list.data))
	copy(out, list.data[:])
	clear(&list.data)
	return out
}

attribute_allowed :: proc(name: string) -> bool {
	for key in ([]string{"id", "dataType", "position", "items", "nextID", "nAttributes", "Entities"}) {
		if strings.equal_fold(name, key) {return false}
	}
	return true
}

attribute_path :: proc(prefix, name: string) -> string {
	if prefix == "" {return strings.clone(name)}
	return fmt.aprintf("%s/%s", prefix, name)
}

attribute_value :: proc(value: string) -> bool {
	return len(value) <= 65536 && !strings.contains(value, "\x00") && utf8.valid_string(value)
}

add_attribute :: proc(
	list: ^Attribute_List,
	key, value: string,
	numeric: bool,
	span: Attribute_Span,
) -> bool {
	if len(key) == 0 ||
	   len(key) > 512 ||
	   len(list.data) >= 4096 ||
	   !attribute_value(value) ||
	   list.bytes + len(value) > (4 << 20) ||
	   key in list.seen {return false}
	if list.target == key {
		list.match = span
		list.found = true
		list.index = len(list.data)
	}
	entry := Attribute{strings.clone(key), strings.clone(value), numeric}
	list.seen[entry.path] = true
	list.bytes += len(value)
	append(&list.data, entry)
	return true
}

// Only suggest fields with a known storage type on an existing block.
// Leave the original document untouched until the user edits a value.
attribute_defaults :: proc(list: ^Attribute_List, kind, prefix: string, at: int) -> bool {
	defaults: []Attribute
	if prefix == "PositionInfo" && kind == "Object" && !("PositionInfo/angles[0]" in list.seen) {
		defaults = []Attribute{{"PositionInfo/angles[1]", "0", true}}
	}
	if prefix == "Attributes" && kind == "Object" {
		defaults = []Attribute {
			{"Attributes/name", "", false},
			{"Attributes/init", "", false},
			{"Attributes/description", "", false},
			{"Attributes/unitPos", "auto", false},
			{"Attributes/skill", "0.5", true},
			{"Attributes/health", "1", true},
			{"Attributes/isPlayable", "0", true},
		}
	} else if prefix == "Attributes" && kind == "Trigger" {
		defaults = []Attribute {
			{"Attributes/name", "", false},
			{"Attributes/text", "", false},
			{"Attributes/condition", "this", false},
			{"Attributes/onActivation", "", false},
			{"Attributes/onDeactivation", "", false},
		}
	} else if prefix == "" && kind == "Marker" {
		defaults = []Attribute{{"text", "", false}, {"angle", "0", true}, {"alpha", "1", true}}
	}
	for field in defaults {
		if field.path in list.seen {continue}
		if !add_attribute(list, field.path, field.value, field.numeric, {at, at, 0}) {return false}
	}
	return true
}

validate_attribute :: proc(list: ^Attribute_List, value: string) -> bool {
	if !list.found || !attribute_value(value) {return false}
	field := list.data[list.index]
	if field.path == "Attributes/unitPos" {
		_, valid := parse_stance(value)
		return valid && !field.numeric
	}
	if !field.numeric {return true}
	v, ok := number(value)
	if !ok {return false}
	switch field.path {
	case "Attributes/skill", "Attributes/health", "alpha":
		return v >= 0 && v <= 1
	case "Attributes/isPlayable", "Attributes/isPlayer":
		return v == 0 || v == 1
	}
	return true
}
