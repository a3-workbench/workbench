// SPDX-License-Identifier: MPL-2.0
package mission

import "core:strconv"
import "core:strings"
import "core:unicode/utf8"

Error :: enum {
	None,
	Unsupported,
	Syntax,
	Duplicate,
	Invalid_Position,
	Not_Found,
}

Parser :: struct {
	source:  string,
	at:      int,
	token:   Token,
	err:     Error,
	mission: bool,
	ids:     map[int]bool,
	target:  int,
	result:  [3]Token,
}

Scope :: enum {
	Root,
	Mission,
	Entities,
	Item,
	Other,
}

Item :: struct {
	id:       Token,
	kind:     Token,
	position: [3]Token,
}

child_scope :: proc(p: ^Parser, parent: Scope, name: string) -> Scope {
	if parent == .Root && name == "Mission" {
		if p.mission {p.err = .Duplicate}
		p.mission = true
		return .Mission
	}
	if (parent == .Mission || parent == .Item) && name == "Entities" {return .Entities}
	if parent == .Entities && strings.has_prefix(name, "Item") && len(name) > 4 {
		for i := 4; i < len(name); i += 1 {
			if !digit(name[i]) {return .Other}
		}
		return .Item
	}
	return .Other
}

finish_item :: proc(p: ^Parser, item: Item) {
	if item.kind.text == "" || item.kind.text[0] != '"' {
		p.err = .Syntax
		return
	}
	n: int
	id, ok := strconv.parse_int(item.id.text, 10, &n)
	if !ok || n != len(item.id.text) || id < 0 || id > 0x7fffffff {
		p.err = .Syntax
		return
	}
	if p.ids[id] {
		p.err = .Duplicate
		return
	}
	p.ids[id] = true
	if item.kind.text != `"Waypoint"` {return}
	for token in item.position {
		if _, valid := number(token.text); !valid {
			p.err = .Invalid_Position
			return
		}
	}
	if id == p.target {p.result = item.position}
}

// Unknown arrays may contain nested arrays, strings and numeric fields.
value :: proc(p: ^Parser, depth: int) {
	if depth > 128 {
		p.err = .Unsupported
		return
	}
	if accept(p, "{") {
		for p.err == .None && p.token.text != "}" {
			value(p, depth + 1)
			if !accept(p, ",") {break}
		}
		expect(p, "}")
		return
	}
	text := p.token.text
	if text != "" && text[0] == '"' {
		advance(p)
		// Eden splits multiline expressions into strings joined by a literal \n.
		for accept(p, `\n`) {
			if p.token.text == "" || p.token.text[0] != '"' {
				p.err = .Syntax
				return
			}
			advance(p)
		}
	} else if _, ok := number(text); ok {
		advance(p)
	} else if p.err == .None {
		p.err = .Syntax
	}
}

property :: proc(p: ^Parser, item: ^Item, key: string, depth: int) {
	array := accept(p, "[")
	if array {expect(p, "]")}
	expect(p, "=")
	if p.err != .None {return}
	if item != nil && key == "position" {
		if !array || item.position[0].text != "" {
			p.err = .Invalid_Position
			return
		}
		expect(p, "{")
		for i in 0 ..< 3 {
			if i > 0 {expect(p, ",")}
			if p.err != .None {return}
			if _, ok := number(p.token.text); !ok {
				p.err = .Invalid_Position
				return
			}
			item.position[i] = p.token
			advance(p)
		}
		expect(p, "}")
	} else {
		if array != (p.token.text == "{") {
			p.err = .Syntax
			return
		}
		if item != nil && (key == "id" || key == "dataType") {
			field := &item.id if key == "id" else &item.kind
			if field.text != "" {
				p.err = .Duplicate
				return
			}
			field^ = p.token
		}
		value(p, depth)
	}
	expect(p, ";")
}

parse_block :: proc(p: ^Parser, scope: Scope, depth: int) {
	if depth > 128 {
		p.err = .Unsupported
		return
	}
	item: Item
	for p.err == .None && p.token.text != "" && p.token.text != "}" {
		is_class := accept(p, "class")
		name := p.token.text
		if name == "" || !letter(name[0]) {
			p.err = .Syntax
			return
		}
		advance(p)
		if is_class {
			expect(p, "{")
			if p.err != .None {return}
			parse_block(p, child_scope(p, scope, name), depth + 1)
			expect(p, "}")
			expect(p, ";")
		} else {
			property(p, &item if scope == .Item else nil, name, depth)
		}
	}
	if p.err == .None && scope == .Item {finish_item(p, item)}
}

parse :: proc(source: string, id: int) -> ([3]Token, Error) {
	if strings.index_byte(source, 0) >= 0 || !utf8.valid_string(source) {
		return {}, .Unsupported
	}
	p := Parser {
		source = source,
		target = id,
	}
	defer delete(p.ids)
	if strings.has_prefix(source, "\xEF\xBB\xBF") {p.at = 3}
	advance(&p)
	parse_block(&p, .Root, 0)
	if p.err != .None {return {}, p.err}
	if !p.mission || p.token.text != "" {return {}, .Syntax}
	return p.result, .None
}

validate :: proc(source: string) -> Error {
	_, err := parse(source, -1)
	return err
}
