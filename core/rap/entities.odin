// SPDX-License-Identifier: MPL-2.0
package rap

import "../mission"

Entity :: mission.Entity

Item :: struct {
	id_offset:                         int,
	display:                           mission.Display,
	entity:                            Entity,
	seen_type, seen_class, positioned: bool,
	position_offset:                   int,
}

// Only positioned entities are returned, including children of groups and layers.
// Delete the array after use. String fields borrow the source buffer.
map_entities :: proc(source: string) -> ([dynamic]Entity, Error) {
	entities: [dynamic]Entity
	_, err := parse(source, &entities)
	if err != .None {
		delete(entities)
		return nil, err
	}
	return entities, .None
}

map_scalar :: proc(r: ^Reader, item: ^Item, name: string, kind: u8) {
	switch name {
	case "id":
		if kind != 2 || item.entity.id != -1 {
			r.err = .Malformed
			return
		}
		item.id_offset = r.at
		item.entity.id = word(r)
		if item.entity.id > 0x7fff_ffff {r.err = .Malformed}
	case "type":
		if item.seen_class {
			r.err = .Malformed
			return
		}
		item.seen_class = true
		if kind == 0 {
			item.entity.object_type = text(r)
		} else {
			// A non-object can have a numeric type rather than a class name.
			skip_value(r, kind, 0)
		}
	case:
		display_scalar(r, item, name, kind)
	}
}

array_property :: proc(r: ^Reader, scope: Scope, item, parent: ^Item) {
	name := text(r)
	if name == "angles" && scope == .Position_Info && parent != nil && r.entities != nil {
		parent.entity.angles = read_angles(r)
	}
	if (r.entities == nil && r.edit == nil && r.layout == nil) ||
	   name != "position" ||
	   (scope != .Item && scope != .Position_Info) {
		skip_value(r, 3, 0)
		return
	}
	target := parent if scope == .Position_Info else item
	length := count(r)
	if r.err != .None {return}
	if target == nil || target.positioned || length != 3 {
		r.err = .Malformed
		return
	}
	target.position_offset = r.at
	for &value in target.entity.position {
		kind := octet(r)
		if r.err != .None {return}
		if kind != 1 && kind != 2 {
			r.err = .Malformed
			return
		}
		bits := u32(word(r))
		if r.err != .None {return}
		if kind == 1 {
			// Reject NaNs and infinities before any coordinate conversion.
			if bits & 0x7f80_0000 == 0x7f80_0000 {
				r.err = .Malformed
				return
			}
			value = f64(transmute(f32)bits)
		} else {
			value = f64(i32(bits))
		}
	}
	target.positioned = true
}

display_scalar :: proc(r: ^Reader, item: ^Item, name: string, kind: u8) {
	if r.entities == nil {skip_value(r, kind, 0); return}
	switch kind {
	case 0:
		mission.display_string(&item.display, name, text(r))
	case 1:
		mission.display_number(&item.display, name, f64(transmute(f32)u32(word(r))))
	case 2:
		mission.display_number(&item.display, name, f64(i32(word(r))))
	case:
		skip_value(r, kind, 0)
	}
}

// The generic array reader still validates and consumes this field.
@(private)
read_angles :: proc(r: ^Reader) -> [3]f64 {
	cursor := r^
	if count(&cursor) != 3 {return {}}
	out: [3]f64
	for &v in out {
		k := octet(&cursor)
		if k != 1 && k != 2 {return {}}
		bits := u32(word(&cursor))
		v = f64(transmute(f32)bits) if k == 1 else f64(i32(bits))
		if cursor.err != .None || !(abs(v) <= 1e5) {return {}}
	}
	return out
}
