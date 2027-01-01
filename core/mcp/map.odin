// SPDX-License-Identifier: MPL-2.0
package mcp

import "../mission"
import "../scene"
import "../terrain"
import "core:encoding/json"
import "core:strings"

Point :: struct {
	id:                 int,
	kind, class, label: string,
	position:           [3]f64,
}

Page :: struct {
	points: [dynamic]Point,
	total:  int,
}

query :: proc(s: ^Server, a: json.Object, world: bool, offset, limit: int) -> (string, bool) {
	x, z, r := number(a, "east"), number(a, "north"), number(a, "radius", 50)
	near := world || "east" in a || "north" in a || "radius" in a
	if near &&
	   (!("east" in a && "north" in a) ||
			   r <= 0 ||
			   r > 2000) {return "Supply east, north and radius up to 2000 metres", true}
	page := Page {
		points = make([dynamic]Point, 0, limit, context.temp_allocator),
	}
	filter := text(a, "contains")
	if world {
		if s.addons == "" ||
		   x < 0 ||
		   z < 0 ||
		   x >= 30720 ||
		   z >= 30720 {return "Expected coordinates on Altis", true}
		if s.heights == nil {s.heights, _ = terrain.load_heights(s.addons)}
		if s.world.objects == nil {
			s.world, _ = terrain.load_objects(s.addons)
			if s.world.objects != nil {s.index = terrain.build_index(s.world.objects)}
		}
		if s.heights == nil || s.world.objects == nil {return "Cannot load local Altis data", true}
		for i in terrain.nearby(s.index, f32(x), f32(z), f32(r)) {
			o := s.world.objects[i]
			p := o.position
			dx, dz := f64(p.x) - x, f64(p.z) - z
			name := s.world.models[o.model]
			if dx * dx + dz * dz > r * r || !strings.contains(name, filter) {continue}
			if page.total >= offset && len(page.points) < limit {
				append(
					&page.points,
					Point {
						int(o.id),
						"Object",
						short(name, 120),
						"",
						{f64(p.x), f64(p.y), f64(p.z)},
					},
				)
			}
			page.total += 1
		}
		height := s.heights[int(z / 7.5) * 4096 + int(x / 7.5)]
		return encode(struct {
				height:  f32,
				objects: Page,
			}{height, page}), false
	}
	source, readable := read(s, text(a, "path"), true)
	if !readable {return "Cannot read SQM", true}
	defer delete(source)
	items, err := scene.read(source)
	defer delete(items)
	if err != .None {return "Unsupported SQM", true}
	for p in items {
		dx, dz := p.position.x - x, p.position.z - z
		if near && dx * dx + dz * dz > r * r {continue}
		if !strings.contains(p.kind, filter) &&
		   !strings.contains(p.object_type, filter) &&
		   !strings.contains(p.label, filter) {continue}
		if page.total >= offset && len(page.points) < limit {
			append(
				&page.points,
				Point {
					p.id,
					short(p.kind, 32),
					short(p.object_type, 120),
					short(p.label, 96),
					p.position,
				},
			)
		}
		page.total += 1
	}
	return encode(page), false
}

edit :: proc(s: ^Server, a: json.Object) -> (string, bool) {
	source, readable := read(s, text(a, "path"), true)
	if !readable {return "Cannot read SQM", true}
	defer delete(source)
	items, err := scene.read(source)
	defer delete(items)
	if err != .None {return "Unsupported SQM", true}
	n := len(items)
	pos := [3]f64{number(a, "east"), number(a, "elevation"), number(a, "north")}
	for v in pos {if !(abs(v) <= 1e8) {return "Coordinate out of range", true}}
	if ("class" in a) == ("id" in a) {return "Supply either class or id", true}
	if "class" in a {
		id, ok := scene.next_id(source)
		if !ok {return "Cannot allocate an entity id", true}
		append(
			&items,
			mission.Entity {
				id = id,
				kind = "Object",
				object_type = text(a, "class"),
				position = pos,
			},
		)
	} else {
		id := int(number(a, "id"))
		found := false
		for &item in items {
			if item.id != id || id < 0 {continue}
			if found {return "Ambiguous entity id", true}
			item.position = pos
			found = true
		}
		if !found {return "Entity not found", true}
	}
	out, status := scene.serialize(source, items[:], n)
	if status != .None {return "Cannot serialize mission edits", true}
	defer delete(out)
	return write(s, text(a, "output"), out, true)
}
