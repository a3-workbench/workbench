// SPDX-License-Identifier: MPL-2.0
package mcp

import "../mission"
import "../project"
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

// Discovery uses only the explicitly enabled installation. The request
// supplies an identifier, never an archive path or additional search root.
select_world :: proc(s: ^Server, name: string) -> string {
	if s.addons == "" {return "Addons unavailable"}
	if !project.valid_world(name) {return "Expected a world ID"}
	if strings.equal_fold(name, s.world_id) {return ""}
	src, reason := terrain.find_world(s.addons, name, "")
	if reason != "" {return "World not found in the configured installation"}
	defer terrain.destroy_source(&src)
	clear_world(s)
	grid, problem := terrain.load_heightmap(src.path, src.entry)
	if problem != "" {return "Cannot load world heights"}
	s.world_id = strings.clone(name)
	s.grid = grid
	s.world, problem = terrain.source_objects(src.path, src.entry)
	s.scenery = problem == ""
	if s.scenery {s.index = terrain.build_index(s.world.objects)}
	return ""
}

world_id :: proc(a: json.Object) -> string {
	if "world" in a {return text(a, "world")}
	return "Altis"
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
		if reason := select_world(s, world_id(a)); reason != "" {return reason, true}
		grid := s.grid
		if !(x >= 0 &&
			   z >= 0 &&
			   x < grid.size &&
			   z < grid.size) {return "Coordinates outside the selected world", true}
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
		step := grid.size / f64(grid.side)
		column, row := min(int(x / step), grid.side - 1), min(int(z / step), grid.side - 1)
		height := grid.samples[row * grid.side + column]
		return encode(struct {
					height:            f32,
					objects:           Page,
					scenery_available: bool,
				}{height, page, s.scenery}), false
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
