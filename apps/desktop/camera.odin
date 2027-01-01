// SPDX-License-Identifier: MPL-2.0
package main

import "core:fmt"
import "core:math"
import sdl "vendor:sdl3"

Orbit :: struct {
	center:               [2]f64,
	distance, yaw, pitch: f64,
	orbit, pan:           bool,
}

map_area :: proc(a: Region) -> Region {
	b := a
	if desk.mode == .Split {b.w = a.w / 2 - 1}
	return b
}

camera_area :: proc(a: Region) -> Region {
	if desk.mode == .Relief {return a}
	if desk.mode == .Split {return {a.x + a.w / 2 + 1, a.y, a.w - a.w / 2 - 1, a.h}}
	return {}
}

center_camera :: proc(m: ^Mission_Map, all := false) {
	center := m.center
	distance := clamp(max(m.span.x, m.span.y) / m.zoom, 550, 16500)
	if !all && m.selected >= 0 {
		p := m.points[m.selected].position
		center = {p.x, p.z}
		distance = 900
	}
	if center.x < 100 || center.y < 100 || center.x > 30620 || center.y > 30620 {
		center = m.origin
	}
	desk.camera = Orbit {
		center   = center,
		distance = distance,
		yaw      = 0.24,
		pitch    = 0.61,
	}
}

camera_event :: proc(v: ^Preview, e: ^sdl.Event, a: Region) -> bool {
	c := &desk.camera
	if e.type == .WINDOW_FOCUS_LOST || e.type == .MOUSE_BUTTON_UP {
		c.orbit = false; c.pan = false
		return false
	}
	if !c.orbit && !c.pan && !inside(a) {return false}
	#partial switch e.type {
	case .MOUSE_MOTION:
		dx, dy := f64(e.motion.xrel), f64(e.motion.yrel)
		if c.orbit {
			c.yaw -= dx * 0.005
			c.pitch = clamp(c.pitch + dy * 0.004, 0.18, 1.5)
		}
		if c.pan {
			scale := c.distance / f64(max(a.h, 1))
			c.center.x = clamp(
				c.center.x + (-dx * math.cos(c.yaw) + dy * math.sin(c.yaw)) * scale,
				0,
				30720,
			)
			c.center.y = clamp(
				c.center.y + (dx * math.sin(c.yaw) + dy * math.cos(c.yaw)) * scale,
				0,
				30720,
			)
		}
	case .MOUSE_WHEEL:
		delta := e.wheel.y if e.wheel.direction != .FLIPPED else -e.wheel.y
		c.distance = clamp(c.distance * (1 - 0.15 * f64(clamp(delta, -3, 3))), 140, 29000)
	case .MOUSE_BUTTON_DOWN:
		if e.button.button == sdl.BUTTON_LEFT {
			c.orbit = true
			for p, i in v.scene.points {
				x, y, ok := relief_project(
					a,
					desk.heights,
					c.center,
					c.distance,
					c.yaw,
					c.pitch,
					{p.position.x, p.position.z},
				)
				if ok && abs(desk.x - x) < 10 && abs(desk.y - y) < 10 {
					v.scene.selected = i; desk.scroll = max(0, i - 4); c.orbit = false; break
				}
			}
		} else {c.pan = true}
	}
	return true
}

perspective :: proc(v: ^Preview, r: ^sdl.Renderer, a: Region) {
	c := desk.camera
	sdl.SetRenderClipRect(r, &sdl.Rect{i32(a.x), i32(a.y), i32(a.w), i32(a.h)})
	defer sdl.SetRenderClipRect(r, nil)
	dialog_rect(r, a.x, a.y, a.w, a.h, 0x1B2F3D)
	if !relief_draw(r, a, desk.background, desk.heights, c.center, c.distance, c.yaw, c.pitch) {
		ui_text(r, a.x + 15, a.y + 15, "Terrain rendering failed", Gold)
		return
	}
	for p, i in v.scene.points {
		x, y, ok := relief_project(
			a,
			desk.heights,
			c.center,
			c.distance,
			c.yaw,
			c.pitch,
			{p.position.x, p.position.z},
		)
		if !ok {continue}
		dialog_rect(r, x - 6, y - 6, 13, 13, Edge)
		dialog_rect(r, x - 4, y - 4, 9, 9, Gold if i == v.scene.selected else point_color(p.kind))
	}
	tag := fmt.tprintf("Altis    %.0f m    %.0f°", c.distance, c.pitch * 180 / math.PI)
	dialog_rect(r, a.x + 12, a.y + a.h - 42, ui_width(tag) + 22, 30, Pane)
	ui_text(r, a.x + 23, a.y + a.h - 36, tag, Ink)
}
