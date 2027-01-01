// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/input"
import "../../core/mesh"
import "../../core/odol"
import "core:fmt"
import "core:os"
import "core:strings"
import sdl "vendor:sdl3"

Model_View :: struct {
	active, dragging, stale, partial: bool,
	width, height:                    int,
	format:                           string,
	geometry:                         mesh.Mesh,
	camera:                           mesh.Camera,
	frame:                            ^sdl.Texture,
}

destroy_model :: proc(m: ^Model_View) {
	if m.frame != nil {sdl.DestroyTexture(m.frame)}
	mesh.destroy(&m.geometry)
	m^ = {}
}

reset_model :: proc(m: ^Model_View) {
	m.camera = {
		yaw   = 0.54,
		pitch = 0.37,
		zoom  = 1,
	}
	m.stale = true
}

open_model :: proc(v: ^Preview, path: string) -> bool {
	data, read := input.read(path, 32 << 20)
	if !read {v.status = "Cannot read model (32 MiB limit)."; return false}
	defer delete(data)
	return open_model_bytes(v, path, data)
}

open_model_bytes :: proc(v: ^Preview, path: string, data: []u8) -> bool {
	if len(data) < 4 ||
	   len(data) > 32 << 20 {v.status = "Invalid model size (32 MiB limit)."; return false}
	obj: mesh.Mesh
	ok: bool
	format := "OBJ"
	if len(path) >= 4 && strings.equal_fold(path[len(path) - 4:], ".p3d") {
		switch string(data[:4]) {
		case "ODOL":
			format = "P3D   ODOL"
			obj, ok = odol.parse(data)
		case "MLOD":
			format = "P3D   MLOD"
			obj, ok = mesh.parse_mlod(data)
		}
		if !ok || !mesh.fit_preview(&obj) {
			mesh.destroy(&obj)
			v.status = "Cannot preview P3D. Expected an ODOL v73 or MLOD visual mesh."
			return false
		}
	} else {
		obj, ok = mesh.parse(string(data))
		if !ok {v.status = "Invalid OBJ geometry or over 500,000 vertices or triangles."; return false}
	}
	name := strings.clone(path)
	destroy_preview(v)
	v.path = name
	v.model.geometry = obj
	v.model.format = format
	v.model.active = true
	reset_model(&v.model)
	desk.welcome = false
	return true
}

model_event :: proc(v: ^Preview, r: ^sdl.Renderer, e: ^sdl.Event) {
	m := &v.model
	#partial switch e.type {
	case .KEY_DOWN:
		if e.key.repeat {return}
		#partial switch e.key.scancode {
		case .F:
			reset_model(m)
		case .W:
			m.camera.edges = !m.camera.edges; m.stale = true
		case .O:
			if e.key.mod & sdl.KMOD_CTRL != {} {choose_file(desk.window)}
		}
	case .MOUSE_WHEEL:
		y := e.wheel.y
		if e.wheel.direction == .FLIPPED {y = -y}
		m.camera.zoom = clamp(m.camera.zoom * (1 + 0.12 * clamp(y, -3, 3)), 0.1, 12)
		m.stale = true
	case .MOUSE_BUTTON_DOWN:
		if e.button.button != sdl.BUTTON_LEFT ||
		   !sdl.ConvertEventToRenderCoordinates(r, e) {return}
		x, y := e.button.x, e.button.y
		if y >= 36 && y < 76 {
			if x < 94 {choose_file(desk.window)}
			if x >= 94 && x < 176 {reset_model(m)}
			if x >= 176 && x < 280 {m.camera.edges = !m.camera.edges; m.stale = true}
		} else if y >= 76 {
			m.dragging = true
			if e.button.clicks == 2 {reset_model(m)}
		}
	case .WINDOW_FOCUS_LOST, .MOUSE_BUTTON_UP:
		m.dragging = false
	case .MOUSE_MOTION:
		if m.dragging {
			m.camera.yaw += e.motion.xrel * 0.008
			m.camera.pitch = clamp(m.camera.pitch + e.motion.yrel * 0.008, -1.57, 1.57)
			m.stale = true
		}
	}
}

model_frame :: proc(m: ^Model_View, r: ^sdl.Renderer, w, h: int) -> bool {
	scale := min(f32(1), 1600 / f32(w), 1200 / f32(h))
	rw, rh := max(1, int(f32(w) * scale)), max(1, int(f32(h) * scale))
	if rw != m.width || rh != m.height {
		if m.frame != nil {sdl.DestroyTexture(m.frame)}
		m.frame = sdl.CreateTexture(r, .RGBA32, .STATIC, i32(rw), i32(rh))
		if m.frame == nil {return false}
		m.width, m.height = rw, rh
		m.stale = true
	}
	if m.stale {
		pixels := make([]mesh.Pixel, rw * rh)
		defer delete(pixels)
		m.partial = !mesh.render(m.geometry, m.camera, rw, rh, pixels)
		if !sdl.UpdateTexture(m.frame, nil, raw_data(pixels), i32(4 * rw)) {return false}
		m.stale = false
	}
	rect := sdl.FRect{0, 76, f32(w), f32(h)}
	return sdl.RenderTexture(r, m.frame, nil, &rect)
}

draw_model :: proc(v: ^Preview, r: ^sdl.Renderer, w, h: int) -> bool {
	m := &v.model
	if h > 104 && !model_frame(m, r, w, h - 104) {return false}
	dialog_rect(r, 0, 0, w, 36, Edge)
	brand(r, 13, 8)
	ui_text(r, 43, 9, "Workbench", Ink, true)
	icon(r, 182, 10, .Box, Soft)
	ui_text(r, 205, 9, "Model preview", Soft)
	ui_text(r, 346, 9, os.base(v.path), Ink, false, max(0, w - 358))
	dialog_rect(r, 0, 36, w, 40, Pane)
	icon(r, 16, 48, .Folder, Soft)
	ui_text(r, 40, 47, "Open", Ink)
	icon(r, 102, 48, .Focus, Soft)
	ui_text(r, 126, 47, "Fit", Ink)
	icon(r, 182, 48, .Layers, Accent if m.camera.edges else Soft)
	ui_text(r, 206, 47, "Edges", Accent if m.camera.edges else Ink)
	obj := m.geometry
	stats := fmt.tprintf("%d vertices    %d triangles", len(obj.vertices), len(obj.faces))
	ui_text(r, 300, 47, stats, Soft, false, max(0, w - 312))
	size := obj.size
	ui_text(
		r,
		16,
		90,
		fmt.tprintf("%s    %.3f × %.3f × %.3f", m.format, size.x, size.y, size.z),
		Soft,
	)
	dialog_rect(r, 0, h - 28, w, 28, Pane)
	hint := "Drag to orbit     Scroll to zoom     F   Fit     W   Edges     Ctrl+O   Open"
	if m.partial {hint = "Partial preview. Zoom out or simplify the mesh."}
	if v.status != "" {hint = v.status}
	ui_text(
		r,
		16,
		h - 23,
		hint,
		Gold if m.partial || v.status != "" else Soft,
		false,
		max(0, w - 32),
	)
	return sdl.RenderPresent(r)
}

model_smoke :: proc(v: ^Preview, r: ^sdl.Renderer) -> bool {
	e: sdl.Event
	yaw := v.model.camera.yaw
	v.model.dragging = true
	e.type = .MOUSE_MOTION
	e.motion.xrel = 24
	model_event(v, r, &e)
	e.type = .MOUSE_BUTTON_UP
	model_event(v, r, &e)
	if v.model.dragging || v.model.camera.yaw == yaw {return false}
	e = {}
	e.type = .KEY_DOWN
	e.key.scancode = .W
	model_event(v, r, &e)
	e.type = .MOUSE_WHEEL
	e.wheel.y = 1
	model_event(v, r, &e)
	return v.model.camera.edges && v.model.camera.zoom > 1 && draw_preview(v, r)
}
