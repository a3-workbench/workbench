// SPDX-License-Identifier: MPL-2.0
package mcp

import "core:encoding/json"
import "core:fmt"
import "core:strings"

Tool :: struct {
	name, description, required, optional: string,
	write:                                 bool,
}

catalogue := [?]Tool {
	{
		"workspace",
		"List a project directory. Paths are relative. Pages use zero-based offset and limit.",
		"",
		"path offset limit",
		false,
	},
	{
		"read_text",
		"Read numbered source lines, optionally filter by literal substring. Offset counts lines.",
		"path",
		"contains offset limit",
		false,
	},
	{
		"mission",
		"Query positioned SQM entities by kind, class or name and optional east/north radius in metres.",
		"path",
		"contains east north radius offset limit",
		false,
	},
	{
		"routes",
		"List Eden groups and counts. Supply group_id to list that group's waypoints in mission order.",
		"path",
		"group_id offset limit",
		false,
	},
	{
		"attributes",
		"Read mission date and weather, or supply id to page through an entity's fields by path substring.",
		"path",
		"id contains offset limit",
		false,
	},
	{
		"classes",
		"Search installed Arma class names by substring and exact config group. Returns class, group and archive.",
		"",
		"contains group offset limit",
		false,
	},
	{
		"map",
		"Terrain height and nearby static models in metres. Supply a world ID or omit it for Altis.",
		"east north",
		"world radius contains offset limit",
		false,
	},
	{
		"create_project",
		"Create mission, mod or terrain under the workspace root. Only missions accept a world ID.",
		"kind name",
		"world",
		true,
	},
	{
		"write_text",
		"Create a new source file at output. Optional path and find replace one exact match with text in a new copy.",
		"output text",
		"path find",
		true,
	},
	{
		"edit_mission",
		"Write a new SQM copy. Supply id to move an entity or class to place a prop. Coordinates are metres.",
		"path output east elevation north",
		"id class",
		true,
	},
	{
		"edit_waypoint",
		"New SQM copy. Append with east, elevation, north (default type Move), or update id's supplied fields only. Move via edit_mission.",
		"path output group_id",
		"id east elevation north type speed combat formation",
		true,
	},
}

lookup :: proc(s: ^Server, name: string) -> (Tool, bool) {
	for d in catalogue {
		if d.name != name ||
		   d.write && !s.writable ||
		   (name == "classes" || name == "map") && s.addons == "" {continue}
		return d, true
	}
	return {}, false
}

kind_of :: proc(key: string) -> string {
	switch key {
	case "id", "group_id", "offset", "limit":
		return "integer"
	case "east", "north", "elevation", "radius":
		return "number"
	}
	return "string"
}

tools :: proc(s: ^Server) -> string {
	b: strings.Builder
	strings.builder_init(&b, context.temp_allocator)
	strings.write_string(&b, `{"tools":[`)
	first := true
	for d in catalogue {
		if _, ok := lookup(s, d.name); !ok {continue}
		if !first {strings.write_byte(&b, ',')}
		first = false
		keys := strings.fields(join({d.required, " ", d.optional}), context.temp_allocator)
		names := strings.fields(d.required, context.temp_allocator)
		strings.write_string(
			&b,
			join(
				{
					`{"name":`,
					encode(d.name),
					`,"description":`,
					encode(d.description),
					`,"inputSchema":{"type":"object","additionalProperties":false,"properties":{`,
				},
			),
		)
		for key, i in keys {
			if i != 0 {strings.write_byte(&b, ',')}
			strings.write_string(&b, join({encode(key), `:{"type":`, encode(kind_of(key)), "}"}))
		}
		strings.write_string(&b, `},"required":[`)
		for key, i in names {
			if i != 0 {strings.write_byte(&b, ',')}
			strings.write_string(&b, encode(key))
		}
		strings.write_string(&b, "]}}")
	}
	strings.write_string(&b, "]}")
	return strings.to_string(b)
}

number :: proc(a: json.Object, key: string, fallback: f64 = 0) -> f64 {
	#partial switch n in a[key] {
	case i64:
		return f64(n)
	case f64:
		return n
	case:
		return fallback
	}
}

call :: proc(s: ^Server, d: Tool, a: json.Object) -> (string, bool) {
	for key in strings.fields(d.required, context.temp_allocator) {
		if !(key in a) {return fmt.tprintf("Missing %s", key), true}
	}
	allowed := join({" ", d.required, " ", d.optional, " "})
	for key, v in a {
		if key == "" ||
		   strings.contains(key, " ") ||
		   !strings.contains(allowed, join({" ", key, " "})) {return "Unexpected argument", true}
		kind := kind_of(key)
		#partial switch val in v {
		case string:
			if kind != "string" {return "Expected number", true}
		case i64:
			if kind == "string" ||
			   val < -2147483648 ||
			   val > 2147483647 {return "Invalid integer", true}
		case f64:
			if kind != "number" || !(abs(val) <= 1e8) {return "Invalid number", true}
		case:
			return "Invalid argument type", true
		}
	}
	offset, limit := int(number(a, "offset")), int(number(a, "limit", 20))
	if offset < 0 || limit < 1 || limit > 50 {return "Use offset >= 0 and limit 1 to 50", true}
	path := text(a, "path")
	switch d.name {
	case "classes":
		return class_query(s, a, offset, limit)
	case "workspace":
		return directory(s, path, offset, limit)
	case "read_text":
		return lines(s, a, offset, limit)
	case "mission", "map":
		return query(s, a, d.name == "map", offset, limit)
	case "create_project":
		return scaffold(s, a)
	case "write_text":
		return write_text(s, a)
	case "routes", "attributes", "edit_waypoint":
		return mission_detail(s, d.name, a, offset, limit)
	case "edit_mission":
		return edit(s, a)
	}
	return "Unsupported tool", true
}
