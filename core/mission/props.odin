// SPDX-License-Identifier: MPL-2.0
package mission

import "core:fmt"
import "core:strconv"
import "core:strings"

@(private)
valid_prop_class :: proc(name: string) -> bool {
	if len(name) == 0 || len(name) > 255 || !letter(name[0]) {return false}
	for i in 1 ..< len(name) {
		if !letter(name[i]) && !digit(name[i]) {return false}
	}
	return true
}

@(private)
validate_props :: proc(props: []Entity, first: int) -> (int, Error) {
	next := first
	seen: map[int]bool
	defer delete(seen)
	for prop in props {
		if !valid_unit_side(prop) {return 0, .Unsupported}
		if !(prop.kind == "Trigger" && prop.object_type == "EmptyDetectorAreaR50") &&
		   (prop.kind != "Object" || !valid_prop_class(prop.object_type)) {return 0, .Unsupported}
		if prop.id < first || seen[prop.id] {return 0, .Duplicate}
		if prop.id >= 0x7fffffff {return 0, .Unsupported}
		for v in prop.position {
			if !(v >= -3.4e38 && v <= 3.4e38) {return 0, .Invalid_Position}
		}
		seen[prop.id] = true
		next = max(next, prop.id + 1)
	}
	return next, .None
}

@(private)
write_prop :: proc(
	builder: ^strings.Builder,
	prop: Entity,
	index: int,
	eol: string,
	group: ^int,
) -> bool {
	values: [3]string
	buffers: [3][64]u8
	for v, i in prop.position {
		s, ok := strconv.write_float(buffers[i][:], v, 'g', -1, 64, {})
		n, valid := number(s)
		if !ok || !valid || n != v {return false}
		values[i] = s
	}
	fmt.sbprintf(builder, "        class Item%d%s        {{%s", index, eol, eol)
	if side := resolved_unit_side(prop); side != "" {
		write_group(builder, prop, values, side, group^, eol)
		group^ += 1
		return true
	}
	if prop.kind == "Trigger" {
		fmt.sbprintf(builder, "            dataType=\"Trigger\";%s", eol)
		fmt.sbprintf(
			builder,
			"            position[]={{%s,%s,%s};%s",
			values[0],
			values[1],
			values[2],
			eol,
		)
		fmt.sbprintf(builder, "            class Attributes {{};%s", eol)
	} else {
		fmt.sbprintf(builder, "            dataType=\"Object\";%s", eol)
		fmt.sbprintf(
			builder,
			"            class PositionInfo {{ position[]={{%s,%s,%s}; };%s",
			values[0],
			values[1],
			values[2],
			eol,
		)
		fmt.sbprintf(
			builder,
			"            side=\"Empty\";%s            class Attributes {{};%s",
			eol,
			eol,
		)
	}
	fmt.sbprintf(
		builder,
		"            id=%d;%s            type=\"%s\";%s        };%s",
		prop.id,
		eol,
		prop.object_type,
		eol,
		eol,
	)
	return true
}

@(private)
compose_props :: proc(
	source: string,
	props: []Entity,
	info: Insertion,
	next: int,
) -> (
	string,
	Error,
) {
	newline := "\r\n" if strings.contains(source, "\r\n") else "\n"
	fields := [2]Token{info.provider, info.items}
	counts := [2]int{next, info.count + len(props)}
	if fields[0].start > fields[1].start {
		fields[0], fields[1] = fields[1], fields[0]
		counts[0], counts[1] = counts[1], counts[0]
	}
	builder := strings.builder_make(0, len(source))
	success := false
	defer if !success {strings.builder_destroy(&builder)}
	// Insert before the closing brace, retaining its exact indentation.
	at := info.close
	for at > 0 && (source[at - 1] == ' ' || source[at - 1] == '\t') {at -= 1}
	cursor := 0
	inserted := false
	group := next - group_count(props)
	for i in 0 ..= 2 {
		if !inserted && (i == 2 || at < fields[i].start) {
			strings.write_string(&builder, source[cursor:at])
			if at > 0 && source[at - 1] != '\n' {strings.write_string(&builder, newline)}
			for prop, j in props {
				if !write_prop(
					&builder,
					prop,
					info.count + j,
					newline,
					&group,
				) {return "", .Invalid_Position}
				if len(strings.to_string(builder)) >
				   POSITION_DOCUMENT_LIMIT {return "", .Unsupported}
			}
			cursor = at
			inserted = true
		}
		if i == 2 {break}
		token := fields[i]
		strings.write_string(&builder, source[cursor:token.start])
		fmt.sbprintf(&builder, "%d", counts[i])
		cursor = token.start + len(token.text)
	}
	if len(strings.to_string(builder)) + len(source) - cursor >
	   POSITION_DOCUMENT_LIMIT {return "", .Unsupported}
	strings.write_string(&builder, source[cursor:])
	success = true
	return strings.to_string(builder), .None
}

// IDs must be distinct and at least next_id(source). The caller owns the result.
append_props :: proc(source: string, props: []Entity) -> (string, Error) {
	info, err := plan_insert(source)
	if err != .None {return "", err}
	if len(props) == 0 {return strings.clone(source), .None}
	if len(props) > (POSITION_DOCUMENT_LIMIT - len(source)) / 128 {return "", .Unsupported}
	next, status := validate_props(props, info.next)
	if status != .None {return "", status}
	next += group_count(props)
	if next > 0x7fffffff {return "", .Unsupported}
	result, write_err := compose_props(source, props, info, next)
	if write_err != .None {return "", write_err}
	check, parse_err := plan_insert(result)
	if parse_err != .None || check.next != next || check.count != info.count + len(props) {
		delete(result)
		return "", .Unsupported
	}
	return result, .None
}
