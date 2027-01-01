// SPDX-License-Identifier: MPL-2.0
package rap

import "core:strings"

Scope :: enum {
	Root,
	Mission,
	Entities,
	Item,
	Other,
}
Child :: struct {
	offset: int,
	scope:  Scope,
}

scope_for :: proc(scope: Scope, name: string) -> Scope {
	if scope == .Root && name == "Mission" {return .Mission}
	if (scope == .Mission || scope == .Item) && name == "Entities" {return .Entities}
	if scope == .Entities && len(name) > 4 && strings.has_prefix(name, "Item") {
		for i in 4 ..< len(name) {
			if name[i] < '0' || name[i] > '9' {return .Other}
		}
		return .Item
	}
	return .Other
}

scalar :: proc(r: ^Reader, scope: Scope, seen: ^bool) {
	kind := octet(r)
	name := text(r)
	if r.err != .None {return}
	if scope == .Root && name == "version" {
		if kind != 2 || r.summary.version != 0 {
			r.err = .Malformed
			return
		}
		r.summary.version = word(r)
		if r.err == .None && r.summary.version != 54 {r.err = .Unsupported}
	} else if scope == .Item && name == "dataType" {
		if kind != 0 || seen^ {
			r.err = .Malformed
			return
		}
		seen^ = true
		if text(r) == "Waypoint" {r.summary.waypoints += 1}
		r.summary.entities += 1
	} else {
		skip_value(r, kind, 0)
	}
}

// Eden writes child bodies consecutively in declaration order. Check each
// absolute offset against the cursor instead of seeking to untrusted offsets.
body :: proc(r: ^Reader, scope: Scope, depth: int) {
	if depth > 128 {
		r.err = .Limit
		return
	}
	text(r) // Parent class, empty for standard Eden classes.
	entries := count(r)
	children: [dynamic]Child
	defer delete(children)
	seen_type, seen_mission := false, false
	for _ in 0 ..< entries {
		entry := octet(r)
		if r.err != .None {return}
		switch entry {
		case 0:
			name := text(r)
			offset := word(r)
			if r.err != .None {return}
			if name == "" || offset < r.at || offset >= len(r.data) {
				r.err = .Malformed
				return
			}
			child := scope_for(scope, name)
			if child == .Mission {
				if seen_mission {
					r.err = .Malformed
					return
				}
				seen_mission = true
			}
			r.summary.classes += 1
			if r.summary.classes > 100_000 {
				r.err = .Limit
				return
			}
			append(&children, Child{offset, child})
		case 1:
			scalar(r, scope, &seen_type)
		case 2:
			text(r)
			skip_value(r, 3, 0)
		case 3, 4:
			text(r)
		case:
			r.err = .Unsupported
		}
		if r.err != .None {return}
	}
	if r.err != .None {return}
	if scope == .Root && !seen_mission || scope == .Item && !seen_type {
		r.err = .Malformed
		return
	}
	end := word(r)
	if r.err != .None {return}
	for child in children {
		if child.offset != r.at {
			r.err = .Malformed
			return
		}
		body(r, child.scope, depth + 1)
		if r.err != .None {return}
	}
	if end != r.at {r.err = .Malformed}
}

// Read-only structural inspection of Eden version 54 with an empty enum table.
inspect :: proc(source: string) -> (Summary, Error) {
	if len(source) > 64 * 1024 * 1024 {return {}, .Limit}
	if len(source) < 20 {return {}, .Truncated}
	if source[:12] != "\x00raP\x00\x00\x00\x00\x08\x00\x00\x00" {return {}, .Unsupported}
	r := Reader {
		data   = source,
		at     = 12,
		budget = 1_000_000,
	}
	end := word(&r)
	if end > len(source) - 4 {return {}, .Truncated}
	if end != len(source) - 4 || source[end:] != "\x00\x00\x00\x00" {return {}, .Unsupported}
	r.data = source[:end]
	body(&r, .Root, 0)
	if r.err != .None {return {}, r.err}
	if r.at != end || r.summary.version == 0 {return {}, .Malformed}
	return r.summary, .None
}
