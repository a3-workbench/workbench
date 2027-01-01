// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/terrain"
import "core:fmt"
import "core:math"
import "core:os"
import "core:strings"
import sdl "vendor:sdl3"

altis :: proc(v: ^Preview) -> bool {
	if v.path == "" {return true}
	name := strings.to_lower(os.base(os.dir(v.path)), context.temp_allocator)
	return strings.has_suffix(name, ".altis")
}

load_world :: proc(r: ^sdl.Renderer, extra := "") {
	root := os.get_env("A3WB_ADDONS", context.temp_allocator)
	home := os.get_env("HOME", context.temp_allocator)
	steam := ""
	if len(os.args) > 1 {
		path := os.args[len(os.args) - 1]
		if at := strings.index(path, "/steamapps/compatdata/107410/"); at > 0 {
			steam = fmt.tprintf("%s/steamapps/common/Arma 3/Addons", path[:at])
		}
	}
	paths := []string {
		extra,
		root,
		steam,
		"Addons",
		fmt.tprintf("%s/.local/share/Steam/steamapps/common/Arma 3/Addons", home),
		"C:/Program Files (x86)/Steam/steamapps/common/Arma 3/Addons",
	}
	for path in paths {
		if path == "" || !os.is_file(fmt.tprintf("%s/map_altis.pbo", path)) {continue}
		load_altis_texture(r, path)
		return
	}
}

load_altis_texture :: proc(r: ^sdl.Renderer, path: string) {
	img, err := terrain.load_altis(path, 3)
	if err != "" {fmt.eprintln(err); return}
	defer delete(img.pixels)
	heights, problem := terrain.load_heights(path)
	// Lift the dark satellite mip for use beneath overlays.
	table: [256]u8
	for &value, i in table {value = u8(min(255, f64(i) * 1.24 + 7))}
	for &component in img.pixels {component = table[component]}
	if problem == "" {terrain.shade_water(img, heights)}
	w, h := i32(img.width), i32(img.height)
	atlas := sdl.CreateTexture(r, .RGBA32, .STATIC, w, h)
	if atlas == nil {delete(heights); return}
	if !sdl.UpdateTexture(
		atlas,
		nil,
		raw_data(img.pixels),
		w * 4,
	) {sdl.DestroyTexture(atlas); delete(heights); return}
	sdl.SetTextureScaleMode(atlas, .LINEAR)
	if desk.background != nil {sdl.DestroyTexture(desk.background)}
	delete(desk.heights)
	desk.heights = heights
	desk.background = atlas
}

ground :: proc(r: ^sdl.Renderer, a: Region, center: [2]f64, scale: f64, satellite: bool) {
	dialog_rect(r, a.x, a.y, a.w, a.h, 0x1A2026)
	if !satellite || desk.background == nil {return}
	dialog_rect(r, a.x, a.y, a.w, a.h, 0x1B2F3D)
	size := 30720 * scale
	dest := sdl.FRect {
		f32(f64(a.x + a.w / 2) - center.x * scale),
		f32(f64(a.y + a.h / 2) - (30720 - center.y) * scale),
		f32(size),
		f32(size),
	}
	sdl.RenderTexture(r, desk.background, nil, &dest)
}

grid :: proc(r: ^sdl.Renderer, m: ^Mission_Map, a: Region, scale: f64) -> f64 {
	spacing := f64(0.001)
	for spacing * scale < 100 {spacing *= 10}
	if spacing * scale > 490 {spacing /= 5} else if spacing * scale > 230 {spacing /= 2}
	if !desk.grid {return spacing}
	step := scale * spacing
	left := m.center.x - f64(a.w / 2) / scale
	top := m.center.y + f64(a.h / 2) / scale
	east := math.ceil(left / spacing) * spacing
	north := math.floor(top / spacing) * spacing
	sdl.SetRenderDrawBlendMode(r, sdl.BLENDMODE_BLEND)
	sdl.SetRenderDrawColor(r, 184, 205, 213, 42)
	for x := (east - left) * scale; x < f64(a.w); x += step {
		sdl.RenderLine(r, f32(a.x) + f32(x), f32(a.y), f32(a.x) + f32(x), f32(a.y + a.h))
	}
	for y := (top - north) * scale; y < f64(a.h); y += step {
		sdl.RenderLine(r, f32(a.x), f32(a.y) + f32(y), f32(a.x + a.w), f32(a.y) + f32(y))
	}
	sdl.SetRenderDrawBlendMode(r, sdl.BLENDMODE_NONE)
	return spacing
}

overview :: proc(r: ^sdl.Renderer, v: ^Preview, a: Region, x, w: int) {
	m := &v.scene
	b := Region{x + 13, desk.h - 222, w - 26, 180}
	ui_text(r, b.x, b.y - 28, "Overview", Soft, true)
	small := min(f64(b.w - 20) / max(50, m.span.x), f64(b.h - 20) / max(50, m.span.y))
	sdl.SetRenderClipRect(r, &sdl.Rect{i32(b.x), i32(b.y), i32(b.w), i32(b.h)})
	ground(r, b, m.origin, small, desk.satellite)
	for p, i in m.points {
		xx, yy := project(p, m.origin, small, b.w, b.h)
		dialog_rect(
			r,
			b.x + xx - 2,
			b.y + yy - 2,
			4,
			4,
			Gold if i == m.selected else point_color(p.kind),
		)
	}
	cx := f64(b.w / 2) + (m.center.x - m.origin.x) * small
	cy := f64(b.h / 2) - (m.center.y - m.origin.y) * small
	ratio := small / map_scale(m, a.w, a.h)
	hw, hh := f64(a.w) * ratio / 2, f64(a.h) * ratio / 2
	l, t := int(clamp(cx - hw, 0, f64(b.w - 1))), int(clamp(cy - hh, 0, f64(b.h - 1)))
	right, bottom := int(clamp(cx + hw, 0, f64(b.w - 1))), int(clamp(cy + hh, 0, f64(b.h - 1)))
	if right > l && bottom > t {dialog_rect(r, b.x + l, b.y + t, right - l, bottom - t, Ink, true)}
	sdl.SetRenderClipRect(r, nil)
	register(b, .Overview)
}

draw_map :: proc(view: ^Preview, r: ^sdl.Renderer, w, h: int) -> bool {
	desk.w = w; desk.h = h; desk.count = 0
	frame := layout()
	if desk.mode != .Relief {plan_view(view, r, map_area(frame))}
	if desk.mode == .Split || desk.mode == .Relief {perspective(view, r, camera_area(frame))}
	toolbar(r, view)
	outline(r, &view.scene, frame.x)
	inspector(r, view, frame)
	bottom_bar(r, view, map_area(frame))
	overlays(r, view)
	return sdl.RenderPresent(r)
}

plan_view :: proc(view: ^Preview, r: ^sdl.Renderer, a: Region) {
	m := &view.scene
	scale := map_scale(m, a.w, a.h)
	sdl.SetRenderClipRect(r, &sdl.Rect{i32(a.x), i32(a.y), i32(a.w), i32(a.h)})
	ground(r, a, m.center, scale, desk.satellite)
	spacing := grid(r, m, a, scale)
	for p, i in m.points {
		x, y := project(p, m.center, scale, a.w, a.h)
		if x < 0 || y < 0 || x > a.w || y > a.h || i == m.selected {continue}
		x += a.x; y += a.y
		dialog_rect(r, x - 6, y - 6, 13, 13, Edge)
		dialog_rect(r, x - 4, y - 4, 9, 9, point_color(p.kind))
	}
	if m.selected >= 0 {
		p := m.points[m.selected]
		x, y := project(p, m.center, scale, a.w, a.h)
		if x >= 0 && x <= a.w && y >= 0 && y <= a.h {
			x += a.x; y += a.y
			dialog_rect(r, x - 11, y - 11, 23, 23, Edge)
			dialog_rect(r, x - 11, y - 11, 23, 23, Gold, true)
			icon(r, x - 8, y - 8, entity_icon(p), Gold)
			label := fmt.tprintf("%s %d", p.kind, p.id)
			lx := x + 16 if x + ui_width(label) + 36 < a.x + a.w else x - ui_width(label) - 32
			dialog_rect(r, lx, y - 12, ui_width(label) + 16, 24, Edge)
			ui_text(r, lx + 8, y - 9, label, Ink)
		}
	}
	y := a.y + a.h - 42
	dialog_rect(r, a.x + 12, y, 78, 30, Pane)
	button(r, {a.x + 16, y, 32, 30}, .Minus, "", .Zoom_Out)
	button(r, {a.x + 52, y, 32, 30}, .Plus, "", .Zoom_In)
	tag := fmt.tprintf("%.0f m", spacing) if spacing >= 1 else fmt.tprintf("%.3f m", spacing)
	if desk.grid {
		dialog_rect(r, a.x + 95, y, ui_width(tag) + 22, 30, Pane)
		ui_text(r, a.x + 106, y + 6, tag, Ink)
	}
	sdl.SetRenderClipRect(r, nil)
}
