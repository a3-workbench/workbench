// SPDX-License-Identifier: MPL-2.0
package main

import "core:math"
import sdl "vendor:sdl3"

Mini_Map :: struct {
	box:    Region,
	center: [2]f64,
	scale:  f64,
	world:  bool,
}

mini_layout :: proc(v: ^Preview) -> Mini_Map {
	a := layout()
	info := dock_area(&desk, .Inspector)
	w := info.w - 26
	h := min(w, 252, desk.h - (550 if desk.h >= 760 else 438))
	b := Region{info.x + 13, desk.h - 42 - h, w, h}
	if info.w == 0 ||
	   desk.h <=
		   665 {side := max(80, min(180, a.w / 3, a.h / 3)); b = {a.x + a.w - side - 16, a.y + a.h - side - 16, side, side}}
	w, h = b.w, b.h
	island := island_map(v)
	if island.atlas != nil {
		return {b, {island.size / 2, island.size / 2}, f64(min(w, h)) / island.size, true}
	}
	m := &v.scene
	scale := min(f64(w - 20) / max(50, m.span.x), f64(h - 20) / max(50, m.span.y))
	return {b, m.origin, scale, false}
}

mini_pixel :: proc(o: Mini_Map, p: [2]f64) -> [2]int {
	d := (p - o.center) * o.scale
	return {o.box.x + o.box.w / 2 + int(d.x), o.box.y + o.box.h / 2 - int(d.y)}
}

jump_overview :: proc(v: ^Preview) {
	o := mini_layout(v)
	b := o.box
	p := o.center + [2]f64{f64(desk.x - b.x - b.w / 2), f64(b.y + b.h / 2 - desk.y)} / o.scale
	if o.world {for &n in p {n = clamp(n, 0, 2 * o.center.x)}}
	if desk.mode != .Relief {v.scene.center = p}
	if desk.mode == .Relief ||
	   desk.mode == .Split {desk.camera.center = p; desk.camera.section = 0}
	desk.action = .Overview
}

overview :: proc(r: ^sdl.Renderer, v: ^Preview, a: Region) {
	m := &v.scene
	o := mini_layout(v)
	b := o.box
	ui_text(r, b.x, b.y - 27, "Overview", Ink, true)
	name := island_map(v).name if o.world else "Local"
	width := min(ui_width(name), max(0, b.w - 90))
	ui_text(r, b.x + b.w - width, b.y - 27, name, Soft, false, width)
	sdl.SetRenderClipRect(r, &sdl.Rect{i32(b.x), i32(b.y), i32(b.w), i32(b.h)})
	defer sdl.SetRenderClipRect(r, nil)
	ground(r, island_map(v), b, o.center, o.scale, o.world)
	for p, i in m.points {
		if i == m.selected {continue}
		q := mini_pixel(o, {p.position.x, p.position.z})
		dialog_rect(r, q.x - 2, q.y - 2, 5, 5, Edge)
		dialog_rect(r, q.x - 1, q.y - 1, 3, 3, point_color(p.kind))
	}
	if desk.mode != .Relief {
		c := mini_pixel(o, m.center)
		ratio := o.scale / map_scale(m, a.w, a.h)
		dx, dy := max(2, int(f64(a.w) * ratio / 2)), max(2, int(f64(a.h) * ratio / 2))
		l, t := max(b.x, c.x - dx), max(b.y, c.y - dy)
		w, h := min(b.x + b.w, c.x + dx) - l, min(b.y + b.h, c.y + dy) - t
		if w > 2 && h > 2 {
			dialog_rect(r, l, t, w, h, Edge, true)
			dialog_rect(r, l + 1, t + 1, w - 2, h - 2, 0xF7FAFF, true)
		}
	}
	// Camera is drawn last so a selected object cannot obscure its icon.
	if m.selected >= 0 {
		p := m.points[m.selected].position
		q := mini_pixel(o, {p.x, p.z})
		dialog_rect(r, q.x - 4, q.y - 4, 9, 9, Edge)
		dialog_rect(r, q.x - 3, q.y - 3, 7, 7, Gold, true)
	}
	if desk.mode == .Split || desk.mode == .Relief {mini_camera(r, o)}
	register(b, .Overview)
}

mini_camera :: proc(r: ^sdl.Renderer, o: Mini_Map) {
	c := desk.camera
	cam, ok := relief_camera(
		camera_area(layout()),
		active_heights(),
		c.center,
		c.distance,
		c.yaw,
		c.pitch,
	)
	if !ok {return}
	eye := mini_pixel(o, cam.eye)
	dx := clamp(eye.x, o.box.x + 10, o.box.x + o.box.w - 11)
	dy := clamp(eye.y, o.box.y + 10, o.box.y + o.box.h - 11)
	// Map north is up. SDL rotates clockwise from screen east.
	angle := c.yaw * 180 / math.PI - 90
	for side in ([2]f64{-1, 1}) {
		direction := cam.forward * cam.cosine + cam.right * side * cam.half_w / cam.focal
		norm := math.sqrt(direction.x * direction.x + direction.y * direction.y)
		offset := direction / norm
		length := clamp(cam.radius * norm * o.scale, 22, 65)
		dialog_color(r, 0xDEECFF)
		sdl.RenderLine(
			r,
			f32(dx) + f32(offset.x * 11),
			f32(dy) - f32(offset.y * 11),
			f32(dx) + f32(offset.x * length),
			f32(dy) - f32(offset.y * length),
		)
	}
	map_icon(r, dx, dy, .Video, 0xF2F7FF, 18, angle)
}
