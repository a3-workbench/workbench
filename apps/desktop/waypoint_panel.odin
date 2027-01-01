// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/mission"
import "core:fmt"
import "core:math"
import sdl "vendor:sdl3"

waypoint_panel :: proc() -> Region {
	return {desk.w - 276, 76, 276, 390}
}

route_screen :: proc(v: ^Preview, a: Region, p: [3]f64) -> [2]int {
	m := &v.scene
	x, y := project({position = p}, m.center, map_scale(m, a.w, a.h), a.w, a.h)
	return {x + a.x, y + a.y}
}

draw_route :: proc(r: ^sdl.Renderer, v: ^Preview, g: ^Route_Group) {
	a := layout()
	sdl.SetRenderClipRect(r, &sdl.Rect{i32(a.x), i32(a.y), i32(a.w), i32(a.h)})
	defer sdl.SetRenderClipRect(r, nil)
	prev: [2]int
	if g.leader >= 0 {prev = route_screen(v, a, v.scene.points[g.leader].position)}
	for stop, i in g.stops {
		p := route_screen(v, a, route_position(v, stop))
		if i > 0 || g.leader >= 0 {
			dialog_color(r, Gold)
			route_segment(r, prev, p)
		}
		prev = p
		if p.x < a.x || p.x > a.x + a.w || p.y < a.y || p.y > a.y + a.h {continue}
		color := Gold if route_editor.stop == i else Accent
		if !game_icon(
			r,
			mission.Entity{kind = "Waypoint", object_type = stop.edit.values[0]},
			p.x,
			p.y,
			22,
			color,
		) {map_icon(r, p.x, p.y, .Pin, color, 22)}
		label := fmt.tprintf("%d  %s", i + 1, stop.edit.values[0])
		dialog_rect(r, p.x + 8, p.y - 11, min(168, ui_width(label) + 12), 22, Pane)
		ui_text(r, p.x + 14, p.y - 9, label, color, false, 156)
	}
}

draw_waypoints :: proc(r: ^sdl.Renderer, v: ^Preview) {
	s := &route_editor
	if !s.active {return}
	g := &s.groups[s.group]
	draw_route(r, v, g)
	a := waypoint_panel()
	x, y := a.x, a.y
	dialog_rect(r, x, y, a.w, a.h, Pane)
	dialog_rect(r, x, y, a.w, a.h, Border, true)
	ui_text(r, x + 14, y + 10, "Group route", Ink, true)
	icon(r, x + 247, y + 11, .Cross, Soft)
	ui_text(
		r,
		x + 14,
		y + 40,
		fmt.tprintf("Group %d of %d     %d members", s.group + 1, len(s.groups), g.members),
		Soft,
		false,
		250,
	)
	values: [6]string
	values[0] = fmt.tprintf("ID %d", g.id)
	values[1] = "None"
	if len(g.stops) > 0 {
		values[1] = fmt.tprintf("%d of %d", s.stop + 1, len(g.stops))
		for val, i in g.stops[s.stop].edit.values {values[i + 2] = "Default" if val == "" else val}
	}
	for label, i in ([6]string{"Group", "Waypoint", "Type", "Speed", "Behaviour", "Formation"}) {
		top := y + 67 + i * 37
		ui_text(r, x + 14, top + 5, label, Soft)
		if values[i] == "" {continue}
		dialog_rect(r, x + 96, top, 168, 29, Raised)
		icon(r, x + 100, top + 6, .Minus, Soft)
		icon(r, x + 244, top + 6, .Plus, Soft)
		ui_text(r, x + 122, top + 5, values[i], Ink, false, 118)
	}
	for label, i in ([2]string{"Add on map", "Reset point"}) {
		left := x + 12 + i * 130
		dialog_rect(r, left, y + 298, 122, 31, Chosen if i == 0 && s.placing else Raised)
		ui_text(r, left + 12, y + 305, label, Accent if i == 0 else Ink)
	}
	ui_text(
		r,
		x + 14,
		y + 338,
		"Click map to place" if s.placing else "Ctrl+S    Export mission copy",
		Soft,
	)
	ui_text(r, x + 14, y + 361, "Esc    Close route panel", Soft)
}

route_click :: proc(v: ^Preview, a: Region) {
	s := &route_editor
	g := &s.groups[s.group]
	x, y := desk.x - a.x, desk.y - a.y
	if y < 37 && x > 230 {waypoint_toggle(v); return}
	if y >= 298 && y < 329 {
		if x < 138 {s.placing = !s.placing; return}
		if len(g.stops) == 0 {return}
		stop := &g.stops[s.stop]
		if stop.edit.id < 0 {
			ordered_remove(&g.stops, s.stop)
			s.stop = max(0, s.stop - 1)
		} else {stop.edit.values = stop.original}
		s.revision += 1
		return
	}
	if y < 67 || y >= 67 + 6 * 37 || x < 96 || x >= 264 || (y - 67) % 37 >= 29 {return}
	field := (y - 67) / 37
	direction := -1 if x < 122 else 1
	if field == 0 {
		s.group = (s.group + len(s.groups) + direction) % len(s.groups)
		s.stop = 0
		g = &s.groups[s.group]
		s.placing = false
	} else {
		if len(g.stops) == 0 {return}
		if field != 1 {
			route_cycle(g, s.stop, field - 2, direction)
			return
		}
		s.stop = (s.stop + len(g.stops) + direction) % len(g.stops)
	}
	pos: [3]f64
	switch {
	case len(g.stops) > 0:
		pos = route_position(v, g.stops[s.stop])
	case g.leader >= 0:
		pos = v.scene.points[g.leader].position
	case:
		return
	}
	v.scene.center = {pos.x, pos.z}
}

route_map_click :: proc(v: ^Preview, a: Region) {
	s := &route_editor
	g := &s.groups[s.group]
	if !s.placing {
		for stop, i in g.stops {
			p := route_screen(v, a, route_position(v, stop))
			if abs(p.x - desk.x) < 12 && abs(p.y - desk.y) < 12 {s.stop = i; return}
		}
		return
	}
	pos := point_on_map(&v.scene, a)
	if desk.snap {pos.x = snap_position(pos.x); pos.z = snap_position(pos.z)}
	if abs(pos.x) > 1e8 || abs(pos.z) > 1e8 {return}
	if altis(v) && len(desk.heights) > 0 {
		ok: bool
		pos.y, ok = on_ground(pos.x, pos.z)
		if !ok {v.status = "Place the waypoint inside the terrain."; return}
	}
	change := mission.Route_Change {
		group    = g.id,
		id       = -1,
		position = pos,
		values   = {"Move", "", "", ""},
	}
	append(&g.stops, Route_Stop{edit = change, point = -1})
	s.stop = len(g.stops) - 1
	s.revision += 1
	v.status = "Waypoint added. Ctrl+S exports a mission copy."
}

waypoint_event :: proc(v: ^Preview, e: ^sdl.Event) -> bool {
	s := &route_editor
	if e.type == .KEY_DOWN &&
	   !e.key.repeat &&
	   desk.typing == .None &&
	   !desk.settings &&
	   e.key.scancode == .P &&
	   e.key.mod & sdl.KMOD_SHIFT != {} {
		waypoint_toggle(v)
		return true
	}
	if !s.active {return false}
	if e.type == .KEY_DOWN &&
	   !e.key.repeat &&
	   e.key.scancode ==
		   .G {if e.key.mod & sdl.KMOD_SHIFT != {} {cycle_snap()} else {desk.snap = !desk.snap}; return true}
	panel := waypoint_panel()
	a := layout()
	#partial switch e.type {
	case .KEY_DOWN:
		if e.key.scancode == .ESCAPE {waypoint_toggle(v); v.status = ""}
		if e.key.scancode == .S && e.key.mod & sdl.KMOD_CTRL != {} && !e.key.repeat {map_save(v)}
	case .MOUSE_BUTTON_DOWN:
		desk.x, desk.y = int(e.button.x), int(e.button.y)
		if inside(panel) {
			if e.button.button == sdl.BUTTON_LEFT {route_click(v, panel)}
			return true
		}
		if e.button.button == sdl.BUTTON_LEFT {
			if inside(a) {route_map_click(v, a)}
		} else {map_pointer(&v.scene, e, a)}
	case .MOUSE_MOTION:
		desk.x, desk.y = int(e.motion.x), int(e.motion.y)
		map_pointer(&v.scene, e, a)
	case .MOUSE_BUTTON_UP, .WINDOW_FOCUS_LOST:
		v.scene.pan = false
	case .MOUSE_WHEEL:
		desk.x, desk.y = int(e.wheel.mouse_x), int(e.wheel.mouse_y)
		if !inside(panel) {map_pointer(&v.scene, e, a)}
	}
	return true
}

route_segment :: proc(r: ^sdl.Renderer, start, end: [2]int) {
	a := [2]f64{f64(start.x), f64(start.y)}
	b := [2]f64{f64(end.x), f64(end.y)}
	d := b - a
	length := math.sqrt(d.x * d.x + d.y * d.y)
	if length < 1 {return}
	d /= length
	normal := [2]f64{-d.y, d.x}
	for i in -2 ..= 2 {
		offset := normal * f64(i)
		dialog_color(r, Edge if abs(i) == 2 else Gold)
		sdl.RenderLine(
			r,
			f32(a.x + offset.x),
			f32(a.y + offset.y),
			f32(b.x + offset.x),
			f32(b.y + offset.y),
		)
	}
	if length < 32 {return}
	tip := (a + b) * 0.5 + d * 6
	dialog_color(r, Gold)
	for i in 0 ..< 12 {
		center := tip - d * f64(i)
		wing := normal * (f64(i) * 0.55)
		sdl.RenderLine(
			r,
			f32(center.x - wing.x),
			f32(center.y - wing.y),
			f32(center.x + wing.x),
			f32(center.y + wing.y),
		)
	}
}
