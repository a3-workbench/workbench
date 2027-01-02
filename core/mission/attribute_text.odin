// SPDX-License-Identifier: MPL-2.0
package mission

import "core:fmt"
import "core:strings"

attribute_leaf :: proc(p: ^Parser, list: ^Attribute_List, path: string, depth: int) -> bool {
	if depth > 128 || len(path) > 512 || p.err != .None {return false}
	if accept(p, "{") {
		i := 0
		for p.err == .None && p.token.text != "}" {
			sub := fmt.aprintf("%s[%d]", path, i)
			defer delete(sub)
			if !attribute_leaf(p, list, sub, depth + 1) {return false}
			i += 1
			if !accept(p, ",") {break}
		}
		expect(p, "}")
		return p.err == .None
	}
	token := p.token
	if _, numeric := number(token.text); numeric {
		advance(p)
		return add_attribute(
			list,
			path,
			token.text,
			true,
			{token.start, token.start + len(token.text), 0},
		)
	}
	text := strings.builder_make()
	defer strings.builder_destroy(&text)
	end := token.start
	for {
		part := p.token.text
		if len(part) < 2 || part[0] != '"' || len(part) > 131074 {return false}
		for i := 1; i < len(part) - 1; i += 1 {
			strings.write_byte(&text, part[i])
			if part[i] == '"' {i += 1}
		}
		if len(strings.to_string(text)) > 65536 {return false}
		end = p.token.start + len(part)
		advance(p)
		if !accept(p, `\n`) {break}
		strings.write_byte(&text, '\n')
	}
	return add_attribute(list, path, strings.to_string(text), false, {token.start, end, 0})
}

attribute_block :: proc(
	p: ^Parser,
	list: ^Attribute_List,
	kind, prefix: string,
	depth: int,
) -> bool {
	if depth > 128 || len(prefix) > 512 {return false}
	for p.err == .None && p.token.text != "}" {
		child := accept(p, "class")
		name := p.token.text
		if len(name) == 0 || len(name) > 256 {return false}
		advance(p)
		path := attribute_path(prefix, name)
		defer delete(path)
		if child {
			expect(p, "{")
			if !attribute_block(p, list, kind, path, depth + 1) {return false}
			expect(p, "}")
		} else {
			if accept(p, "[") {expect(p, "]")}
			expect(p, "=")
			if attribute_allowed(name) {
				if !attribute_leaf(p, list, path, depth + 1) {return false}
			} else {value(p, depth)}
		}
		expect(p, ";")
	}
	return p.err == .None && attribute_defaults(list, kind, prefix, p.token.start)
}

collect_text :: proc(source: string, id: int, list: ^Attribute_List) -> bool {
	if id < 0 || len(source) > POSITION_DOCUMENT_LIMIT {return false}
	d := Duplicate_Text {
		target       = id,
		reserved     = -1,
		inspect_only = true,
	}
	info := Insertion {
		duplicate = &d,
	}
	_, err := parse(source, -1, insertion = &info)
	if err != .None || d.start == 0 {return false}
	p := Parser {
		source = source,
		at     = d.start,
	}
	advance(&p)
	return attribute_block(&p, list, d.kind, "", 0) && p.token.start == d.end - 1
}

attributes :: proc(source: string, id: int) -> ([]Attribute, bool) {
	list: Attribute_List
	defer release_attributes(&list)
	if !collect_text(source, id, &list) {return nil, false}
	return take_attributes(&list), true
}

set_attribute :: proc(source: string, id: int, path, value: string) -> (string, bool) {
	list := Attribute_List {
		target = path,
	}
	defer release_attributes(&list)
	if !collect_text(source, id, &list) || !validate_attribute(&list, value) {return "", false}
	b := strings.builder_make()
	defer strings.builder_destroy(&b)
	span := list.match
	if span.start == span.end {
		start := strings.last_index_byte(path, '/') + 1
		if path ==
		   "PositionInfo/angles[1]" {strings.write_string(&b, "angles[]={0,")} else {fmt.sbprintf(&b, "%s=", path[start:])}
	}
	if list.data[list.index].numeric {strings.write_string(&b, value)} else {
		strings.write_byte(&b, '"')
		for c in transmute([]u8)value {
			switch c {
			case '"':
				strings.write_string(&b, `""`)
			case '\n':
				strings.write_string(&b, `"\n"`)
			case:
				strings.write_byte(&b, c)
			}
		}
		strings.write_byte(&b, '"')
	}
	if span.start == span.end && path == "PositionInfo/angles[1]" {strings.write_string(&b, ",0}")}
	if span.start == span.end {strings.write_string(&b, ";\n")}
	change := [1]Replacement {
		{Token{source[span.start:span.end], span.start}, strings.to_string(b)},
	}
	out := replace_tokens(source, 0, len(source), change[:])
	check := Attribute_List {
		target = path,
	}
	defer release_attributes(&check)
	if !collect_text(out, id, &check) || !check.found || check.data[check.index].value != value {
		delete(out)
		return "", false
	}
	return out, true
}
