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
	intel:     ^Intel_Text,
	source:    string,
	at:        int,
	token:     Token,
	err:       Error,
	mission:   bool,
	ids:       map[int]bool,
	target:    int,
	result:    [3]Token,
	entities:  ^[dynamic]Entity,
	spans:     ^[dynamic]Position_Span,
	insertion: ^Insertion,
}

Scope :: enum {
	Intel,
	Root,
	Mission,
	Entities,
	Item,
	Position_Info,
	Attributes,
	Editor_Data,
	Item_Provider,
	Other,
}

Item :: struct {
	angles:      [3]f64,
	nested:      bool,
	display:     Display,
	id:          Token,
	kind:        Token,
	object_type: string,
	position:    [3]Token,
	span:        int,
}

Entity :: struct {
	yaw_delta:                 f64, // Pending rotation relative to the source or edited heading.
	stance:                    Stance,
	squad:                     int, // Pending group override. Zero keeps the SQM parent.
	angles:                    [3]f64,
	id:                        int,
	kind, object_type:         string,
	unit_side:                 string, // Placement hint for a new unit, never inferred from an existing vehicle.
	position:                  [3]f64, // East, elevation, north.
	label, player:             string,
	radius_a, radius_b, angle: f64,
	rectangular:               bool,
}

// Strings borrow source. The caller owns the array. Ignore unpositioned
// groups and layers, but still visit their nested Entities blocks.
map_entities :: proc(source: string) -> ([dynamic]Entity, Error) {
	result: [dynamic]Entity
	_, err := parse(source, -1, &result)
	if err != .None {
		delete(result)
		return nil, err
	}
	return result, .None
}

child_scope :: proc(p: ^Parser, parent: Scope, name: string) -> Scope {
	if p.intel != nil && parent == .Mission && strings.equal_fold(name, "Intel") {return .Intel}
	if p.insertion != nil {
		if parent == .Root && name == "EditorData" {return .Editor_Data}
		if parent == .Editor_Data && name == "ItemIDProvider" {return .Item_Provider}
	}
	if parent == .Root && name == "Mission" {
		if p.mission {p.err = .Duplicate}
		p.mission = true
		return .Mission
	}
	if (parent == .Mission || parent == .Item) && name == "Entities" {return .Entities}
	if parent == .Item && name == "Attributes" && p.entities != nil {return .Attributes}
	if parent == .Item && name == "PositionInfo" && (p.entities != nil || p.insertion != nil) {
		return .Position_Info
	}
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
	id := -1
	if item.id.text != "" || p.entities == nil {
		n: int
		ok: bool
		id, ok = strconv.parse_int(item.id.text, 10, &n)
		if !ok || n != len(item.id.text) || id < 0 || id > 0x7fffffff {
			p.err = .Syntax
			return
		}
		if p.ids[id] {
			p.err = .Duplicate
			return
		}
		p.ids[id] = true
		if p.insertion != nil {p.insertion.next = max(p.insertion.next, id + 1)}
	}
	if item.kind.text != `"Waypoint"` && (p.entities == nil || item.position[0].text == "") {
		return
	}
	position: [3]f64
	for token, i in item.position {
		v, valid := number(token.text)
		if !valid {
			p.err = .Invalid_Position
			return
		}
		position[i] = v
	}
	if p.entities != nil {
		if p.spans != nil {p.spans^[item.span].entity = len(p.entities^)}
		kind := item.kind.text
		e := Entity {
			id          = id,
			kind        = kind[1:len(kind) - 1],
			object_type = item.object_type,
			position    = position,
			angles      = item.angles,
		}
		apply_display(&e, item.display)
		append(p.entities, e)
		return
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

property :: proc(p: ^Parser, item: ^Item, key: string, depth: int, display: ^Display) {
	array := accept(p, "[")
	if array {expect(p, "]")}
	expect(p, "=")
	if p.err != .None {return}
	if display != nil && !array {
		token := p.token.text
		if len(token) >= 2 && token[0] == '"' {
			display_string(display, key, token[1:len(token) - 1])
		} else if n, ok := number(token); ok {
			display_number(display, key, n)
		}
	}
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
		if p.spans != nil && p.err == .None {
			span: Position_Span
			for token, i in item.position {
				span.start[i] = token.start
				span.size[i] = u8(len(token.text))
			}
			item.span = len(p.spans^)
			append(p.spans, span)
		}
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
		if item != nil && key == "type" && len(p.token.text) >= 2 && p.token.text[0] == '"' {
			item.object_type = p.token.text[1:len(p.token.text) - 1]
		}
		value(p, depth)
	}
	expect(p, ";")
}

parse_block :: proc(p: ^Parser, scope: Scope, depth: int, parent: ^Item = nil, start := 0) {
	if depth > 128 {
		p.err = .Unsupported
		return
	}
	item: Item
	header: Entity_Header
	if p.insertion != nil {begin_insert_block(p, scope, depth)}
	for p.err == .None && p.token.text != "" && p.token.text != "}" {
		is_class := accept(p, "class")
		name := p.token.text
		if name == "" || !letter(name[0]) {
			p.err = .Syntax
			return
		}
		advance(p)
		if is_class {
			body_start := p.token.start + 1
			expect(p, "{")
			if p.err != .None {return}
			child := child_scope(p, scope, name)
			if p.insertion != nil && scope == .Entities {
				if child != .Item || !sequential_item(name, header.count) {
					p.err = .Unsupported
					return
				}
				header.count += 1
			}
			if child == .Entities {item.nested = true}
			parse_block(p, child, depth + 1, &item, body_start)
			expect(p, "}")
			expect(p, ";")
		} else {
			if p.insertion != nil {
				if insert_field(p, scope, name, &header) {continue}
				if p.err != .None {return}
			}
			if scope == .Intel && intel_property(p, name) {continue}
			target := &item if scope == .Item else nil
			if scope == .Position_Info && name == "position" {target = parent}
			if scope == .Position_Info && name == "angles" && p.entities != nil {
				parent.angles = read_angles(p)
			}
			display: ^Display
			if scope == .Item && p.entities != nil {display = &item.display}
			if scope == .Attributes {display = &parent.display}
			property(p, target, name, depth, display)
		}
	}
	if p.intel != nil && scope == .Intel {
		if p.intel.end != 0 {p.err = .Duplicate}
		p.intel.end = p.token.start
	}
	if p.intel != nil && scope == .Mission {p.intel.mission_end = p.token.start}
	if p.err == .None && scope == .Item {finish_item(p, item)}
	if p.err == .None && p.insertion != nil {
		end_insert_block(p, scope, depth, header)
		if p.insertion.duplicate != nil {duplicate_block(p, scope, depth, start, item, header)}
	}
}

parse :: proc(
	source: string,
	id: int,
	entities: ^[dynamic]Entity = nil,
	spans: ^[dynamic]Position_Span = nil,
	insertion: ^Insertion = nil,
	intel: ^Intel_Text = nil,
) -> (
	[3]Token,
	Error,
) {
	if strings.index_byte(source, 0) >= 0 || !utf8.valid_string(source) {
		return {}, .Unsupported
	}
	p := Parser {
		intel     = intel,
		source    = source,
		target    = id,
		entities  = entities,
		spans     = spans,
		insertion = insertion,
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

// Orientation is optional. Peek a numeric triple without changing how
// unknown arrays are validated or how source spans are recorded.
@(private)
read_angles :: proc(p: ^Parser) -> [3]f64 {
	cursor := p^
	if !accept(&cursor, "[") ||
	   !accept(&cursor, "]") ||
	   !accept(&cursor, "=") ||
	   !accept(&cursor, "{") {return {}}
	out: [3]f64
	for i in 0 ..< 3 {
		if i > 0 && !accept(&cursor, ",") {return {}}
		v, ok := number(cursor.token.text)
		if !ok || abs(v) > 1e5 {return {}}
		out[i] = v
		advance(&cursor)
	}
	if cursor.token.text != "}" {return {}}
	return out
}
