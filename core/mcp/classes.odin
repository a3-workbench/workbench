// SPDX-License-Identifier: MPL-2.0
package mcp

import "../library"
import "core:encoding/json"
import "core:strings"

class_query :: proc(s: ^Server, a: json.Object, offset, limit: int) -> (string, bool) {
	if s.addons == "" {return "Addons unavailable", true}
	if !s.catalogued {
		s.classes = library.browse(s.addons)
		s.catalogued = true
	}
	group := text(a, "group")
	filter := strings.to_lower(text(a, "contains"), context.temp_allocator)
	entries := make([dynamic]library.Class_Entry, 0, limit, context.temp_allocator)
	total := 0
	for item in s.classes.items {
		if group != "" && !strings.equal_fold(group, item.group) {continue}
		if filter != "" &&
		   !strings.contains(
				   strings.to_lower(item.name, context.temp_allocator),
				   filter,
			   ) {continue}
		if total >= offset && len(entries) < limit {append(&entries, item)}
		total += 1
	}
	return encode(struct {
				entries: []library.Class_Entry,
				total:   int,
			}{entries[:], total}), false
}
