// SPDX-License-Identifier: MPL-2.0
package rap

import "../mission"
import "core:strings"

Scope :: enum {
	Intel,
	Root,
	Editor,
	Provider,
	Mission,
	Entities,
	Item,
	Position_Info,
	Attributes,
	Other,
}
Child :: struct {
	offset: int,
	scope:  Scope,
}

scope_for :: proc(scope: Scope, name: string) -> Scope {
	if scope == .Mission && strings.equal_fold(name, "Intel") {return .Intel}
	if scope == .Item && name == "Attributes" {return .Attributes}
	if scope == .Item && name == "PositionInfo" {return .Position_Info}
	if scope == .Root && name == "EditorData" {return .Editor}
	if scope == .Editor && name == "ItemIDProvider" {return .Provider}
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

scalar :: proc(r: ^Reader, scope: Scope, item: ^Item) {
	kind := octet(r)
	name := text(r)
	if r.err != .None {return}
	if r.intel != nil && scope == .Intel && intel_scalar(r, name, kind) {return}
	if r.layout != nil && layout_scalar(r, scope, name, kind) {return}
	if scope == .Attributes {display_scalar(r, item, name, kind); return}
	if scope == .Root && name == "version" {
		if kind != 2 || r.summary.version != 0 {
			r.err = .Malformed
			return
		}
		r.summary.version = word(r)
		if r.err == .None && r.summary.version != 54 {r.err = .Unsupported}
	} else if scope == .Item && name == "dataType" {
		if kind != 0 || item.seen_type {
			r.err = .Malformed
			return
		}
		item.seen_type = true
		item.entity.kind = text(r)
		if item.entity.kind == "Waypoint" {r.summary.waypoints += 1}
		r.summary.entities += 1
	} else if scope == .Item && (r.entities != nil || r.edit != nil || r.layout != nil) {
		map_scalar(r, item, name, kind)
	} else {
		skip_value(r, kind, 0)
	}
}

// Eden writes child bodies consecutively in declaration order. Check each
// absolute offset against the cursor instead of seeking to untrusted offsets.
body :: proc(r: ^Reader, scope: Scope, depth: int, parent: ^Item = nil) {
	if depth > 128 {
		r.err = .Limit
		return
	}
	parent_name := text(r)
	if r.layout != nil && parent_name != "" {r.err = .Unsupported; return}
	start := r.at
	entries := count(r)
	if r.intel != nil {intel_begin(r, scope, start, entries)}
	if r.layout != nil {begin_class(r, scope, depth, start, entries)}
	children: [dynamic]Child
	defer delete(children)
	item := Item {
		entity = Entity{id = -1},
	}
	seen_mission := false
	for _ in 0 ..< entries {
		entry := octet(r)
		if r.layout != nil &&
		   scope == .Entities &&
		   entry != 0 &&
		   entry != 1 {r.err = .Unsupported; return}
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
			if r.intel != nil {append(&r.intel.refs, Reference{r.at - 4, offset})}
			child := scope_for(scope, name)
			if r.layout != nil {record_child(r, scope, child, name, offset, len(children))}
			if child == .Mission {
				if seen_mission {
					r.err = .Malformed
					return
				}
				seen_mission = true
			}
			r.summary.classes += 1
			if r.summary.classes > 100_000 {r.err = .Limit; return}
			append(&children, Child{offset, child})
		case 1:
			scalar(r, scope, parent if scope == .Attributes else &item)
		case 2:
			array_property(r, scope, &item, parent)
		case 3, 4:
			text(r)
		case:
			r.err = .Unsupported
		}
		if r.err != .None {return}
	}
	if r.err != .None {return}
	if scope == .Root && !seen_mission || scope == .Item && !item.seen_type {
		r.err = .Malformed
		return
	}
	end := word(r)
	if r.err != .None {return}
	if r.intel != nil {intel_end(r, scope, end)}
	if r.layout != nil {record_end(r, scope, depth, end, entries, len(children))}
	for child in children {
		if child.offset != r.at {
			r.err = .Malformed
			return
		}
		body(r, child.scope, depth + 1, &item)
		if r.err != .None {return}
	}
	if end != r.at {r.err = .Malformed}
	if r.err == .None &&
	   scope ==
		   .Item {mission.apply_display(&item.entity, item.display); finish_item(r, &item, depth)}
}

// Read-only structural inspection of Eden version 54 with an empty enum table.
inspect :: proc(source: string) -> (Summary, Error) {
	return parse(source, nil)
}

parse :: proc(
	source: string,
	entities: ^[dynamic]Entity,
	edit: ^Edit = nil,
	layout: ^Layout = nil,
	intel: ^Intel_Layout = nil,
) -> (
	Summary,
	Error,
) {
	if len(source) > 64 * 1024 * 1024 {return {}, .Limit}
	if len(source) < 20 {return {}, .Truncated}
	if source[:12] != "\x00raP\x00\x00\x00\x00\x08\x00\x00\x00" {return {}, .Unsupported}
	r := Reader {
		intel    = intel,
		data     = source,
		layout   = layout,
		at       = 12,
		budget   = 1_000_000,
		entities = entities,
		edit     = edit,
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
