// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/raster"
import "core:fmt"
import "core:math"
import sdl "vendor:sdl3"

Orbit :: struct {
	section:              u32,
	ceiling:              f32,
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
	if !all && m.selected >= 0 && m.selected < len(m.points) {
		p := m.points[m.selected].position
		center = {p.x, p.z}
		distance = 225
	}
	size := active_grid().extent
	if center.x < 0 || center.y < 0 || center.x > size || center.y > size {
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
			c.pitch = clamp(c.pitch + dy * 0.004, 0.06, 1.5)
		}
		if c.pan {
			scale := c.distance / f64(max(a.h, 1))
			c.center.x = clamp(
				c.center.x + (-dx * math.cos(c.yaw) + dy * math.sin(c.yaw)) * scale,
				0,
				active_grid().extent,
			)
			c.center.y = clamp(
				c.center.y + (dx * math.sin(c.yaw) + dy * math.cos(c.yaw)) * scale,
				0,
				active_grid().extent,
			)
		}
	case .MOUSE_WHEEL:
		delta := e.wheel.y if e.wheel.direction != .FLIPPED else -e.wheel.y
		if c.section != 0 && sdl.GetModState() & sdl.KMOD_CTRL != {} {
			c.ceiling = clamp(c.ceiling + delta * 0.5, -12000, 12000)
			return true
		}
		c.distance = clamp(c.distance * (1 - 0.15 * f64(clamp(delta, -3, 3))), 4, 29000)
	case .MOUSE_BUTTON_DOWN:
		if e.button.button == sdl.BUTTON_RIGHT && sdl.GetModState() & sdl.KMOD_CTRL != {} {
			toggle_section(v, a)
			return true
		}
		if e.button.button == sdl.BUTTON_LEFT {
			if desk.previewing {c.orbit = true; return true}
			c.orbit = true
			if id := screen_object(a);
			   id & Mission_Bit != 0 &&
			   int(id &~ Mission_Bit) <
				   len(
					   v.scene.points,
				   ) {grab_object(&v.scene, a, int(id &~ Mission_Bit)); c.orbit = false; return true}
			for p, i in v.scene.points {
				x, y, ok := entity_pixel(a, p.position, p.kind == "Object")
				if ok && abs(desk.x - x) < 10 && abs(desk.y - y) < 10 {
					grab_object(&v.scene, a, i); c.orbit = false; break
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
	accelerated := !scenery.gpu.failed && gpu_supported(r)
	if accelerated {prepare_lighting(v, a)}
	frame, show := scene_begin(&scenery, a, c, accelerated, &v.scene)
	hardware := accelerated && show && gpu_present(&scenery, r, a)
	if accelerated && show && !hardware {
		// A failed hardware pass can leave a target texture and an empty CPU canvas.
		gpu_fallback(&scenery)
		if !raster.begin(frame, a.w, a.h) {return}
	}
	if !hardware && !terrain_layer(r, a, c, frame) {
		ui_text(r, a.x + 15, a.y + 15, "Terrain rendering failed", Gold)
		return
	}
	if show &&
	   !scene_present(
			   &scenery,
			   r,
			   a,
		   ) {ui_text(r, a.x + 15, a.y + 15, "Object rendering failed", Gold)}
	if desk.previewing {if !hardware {preview_light(r, &v.scene, a)}; return}
	for p, i in v.scene.points {
		x, y, ok := entity_pixel(a, p.position, p.kind == "Object")
		if !ok {continue}
		draw_symbol(r, p, x, y, i == v.scene.selected || v.scene.companions[i])
		if inside(a) && abs(x - desk.x) < 10 && abs(y - desk.y) < 10 {hovered = i + 1}
	}
	tag := fmt.tprintf(
		"%s    %.0f m    %.0f°",
		island_map(v).name,
		c.distance,
		c.pitch * 180 / math.PI,
	)
	if underwater_view {tag = fmt.tprintf("%s    Underwater", tag)}
	if scenery.worker !=
	   nil {tag = fmt.tprintf("%s    Loading objects", tag)} else if show {tag = fmt.tprintf("%s    %d objects", tag, scenery.drawn)}
	if c.section !=
	   0 {tag = fmt.tprintf("Cutaway   %.1f m ASL    Ctrl+wheel to adjust    Ctrl+right-click to close", c.ceiling)}
	dialog_rect(r, a.x + 12, a.y + a.h - 42, ui_width(tag) + 22, 30, Pane)
	ui_text(r, a.x + 23, a.y + a.h - 36, tag, Ink)
}
