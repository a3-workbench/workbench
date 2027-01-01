// SPDX-License-Identifier: MPL-2.0
package main

import sdl "vendor:sdl3"

Mini_Map :: struct {
	box:    Region,
	center: [2]f64,
	scale:  f64,
	world:  bool,
}

mini_layout :: proc(v: ^Preview) -> Mini_Map {
	a := layout()
	w := desk.w - a.x - a.w - 26
	h := min(w, 252, desk.h - (550 if desk.h >= 760 else 438))
	b := Region{a.x + a.w + 13, desk.h - 42 - h, w, h}
	if altis(v) && desk.background != nil {
		return {b, {15360, 15360}, f64(min(w, h)) / 30720, true}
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
	if o.world {for &n in p {n = clamp(n, 0, 30720)}}
	if desk.mode != .Relief {v.scene.center = p}
	if desk.mode == .Relief || desk.mode == .Split {desk.camera.center = p}
	desk.action = .Overview
}

overview :: proc(r: ^sdl.Renderer, v: ^Preview, a: Region) {
	m := &v.scene
	o := mini_layout(v)
	b := o.box
	ui_text(r, b.x, b.y - 27, "Overview", Ink, true)
	ui_text(r, b.x + b.w - 48, b.y - 27, "Altis" if o.world else "Local", Soft)
	sdl.SetRenderClipRect(r, &sdl.Rect{i32(b.x), i32(b.y), i32(b.w), i32(b.h)})
	defer sdl.SetRenderClipRect(r, nil)
	ground(r, b, o.center, o.scale, o.world)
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
		desk.heights,
		c.center,
		c.distance,
		c.yaw,
		c.pitch,
	)
	if !ok {return}
	eye := mini_pixel(o, cam.eye)
	target := mini_pixel(o, c.center)
	dialog_color(r, Accent)
	for side in ([2]f64{-1, 1}) {
		tip := mini_pixel(o, c.center + cam.right * side * cam.radius * cam.half_w / cam.focal)
		sdl.RenderLine(r, f32(eye.x), f32(eye.y), f32(tip.x), f32(tip.y))
	}
	dx := clamp(eye.x, o.box.x + 11, o.box.x + o.box.w - 12)
	dy := clamp(eye.y, o.box.y + 11, o.box.y + o.box.h - 12)
	dialog_rect(r, dx - 10, dy - 10, 21, 21, Edge)
	dialog_rect(r, dx - 10, dy - 10, 21, 21, Accent, true)
	icon(r, dx - 8, dy - 8, .Video, Accent)
	dialog_rect(r, target.x - 1, target.y - 1, 3, 3, Accent)
}
