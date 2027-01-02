// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/names"
import "../../core/terrain"
import "core:fmt"
import "core:math"
import "core:os"
import "core:strings"
import sdl "vendor:sdl3"

altis :: proc(v: ^Preview) -> bool {
	if v.path == "" {return true}
	return strings.equal_fold(os.ext(os.base(os.dir(v.path))), ".altis")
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
		names.destroy(&display_names)
		display_names = names.load(path)
		load_previews(path)
		load_game_icons(r, path)
		load_altis_texture(r, path)
		return
	}
}

load_altis_texture :: proc(r: ^sdl.Renderer, path: string) {
	img, err := terrain.load_altis(path, 3)
	if err != "" {fmt.eprintln(err); return}
	defer {if !gpu_supported(r) ||
		   raw_data(gpu_altis.pixels) != raw_data(img.pixels) {delete(img.pixels)}}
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
	clear_island()
	reset_sculpt()
	delete(desk.heights)
	desk.heights = heights
	desk.background = atlas
	if gpu_supported(r) {delete(gpu_altis.pixels); gpu_altis = img}
	release_scenery(&scenery)
	scenery.data.path = strings.clone(path)
	scenery.root = scenery.data.path
}

ground :: proc(
	r: ^sdl.Renderer,
	island: Island_Map,
	a: Region,
	center: [2]f64,
	scale: f64,
	satellite: bool,
) {
	dialog_rect(r, a.x, a.y, a.w, a.h, 0x1A2026)
	if !satellite || island.atlas == nil {return}
	dialog_rect(r, a.x, a.y, a.w, a.h, 0x1B2F3D)
	origin := [2]f64 {
		f64(a.x + a.w / 2) - center.x * scale,
		f64(a.y + a.h / 2) - (island.size - center.y) * scale,
	}
	size := f64(island.atlas.w)
	src, dest, ok := map_crop(a, origin, size, island.size * scale / size)
	if !ok {return}
	sdl.SetTextureScaleMode(island.atlas, .NEAREST if desk.prefs.filter == 1 else .LINEAR)
	sdl.RenderTexture(r, island.atlas, &src, &dest)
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
	opacity := [3]u8{42, 75, 22}
	sdl.SetRenderDrawColor(r, 184, 205, 213, opacity[desk.prefs.grid])
	for x := (east - left) * scale; x < f64(a.w); x += step {
		sdl.RenderLine(r, f32(a.x) + f32(x), f32(a.y), f32(a.x) + f32(x), f32(a.y + a.h))
	}
	for y := (top - north) * scale; y < f64(a.h); y += step {
		sdl.RenderLine(r, f32(a.x), f32(a.y) + f32(y), f32(a.x + a.w), f32(a.y) + f32(y))
	}
	sdl.SetRenderDrawBlendMode(r, sdl.BLENDMODE_NONE)
	return spacing
}


draw_map :: proc(view: ^Preview, r: ^sdl.Renderer, w, h: int) -> bool {
	prepare_island(view, r)
	if scenery.find_site && scenery.worker == nil {next_submerged(view)}
	desk.w = w; desk.h = h; desk.count = 0
	frame := layout()
	if desk.previewing {
		perspective(view, r, {0, 0, w, h})
		icon(r, 14, 14, .Camera, Ink)
		ui_text(r, 40, 13, "Mission preview     Esc to exit", Ink, true)
		return present_editor(r)
	}
	hovered = 0
	if desk.mode != .Relief {plan_view(view, r, map_area(frame))}
	if desk.mode == .Split || desk.mode == .Relief {perspective(view, r, camera_area(frame))}
	toolbar(r, view)
	draw_docks(r, view, frame)
	bottom_bar(r, view, map_area(frame))
	placement_cursor(r, frame)
	hover_tip(r, view, frame)
	draw_waypoints(r, view)
	overlays(r, view)
	draw_project(r)
	if attributes_open() {draw_attributes(r, w, h)}
	if script_open() {draw_script(r, w, h)}
	if sculpt.active {draw_sculpt(r, view)}
	if view.review.active {draw_review(view, r)}
	return present_editor(r)
}

plan_view :: proc(view: ^Preview, r: ^sdl.Renderer, a: Region) {
	m := &view.scene
	scale := map_scale(m, a.w, a.h)
	sdl.SetRenderClipRect(r, &sdl.Rect{i32(a.x), i32(a.y), i32(a.w), i32(a.h)})
	ground(r, island_map(view), a, m.center, scale, desk.satellite)
	if desk.satellite && island_map(view).atlas != nil {detail_map(r, a, m.center, scale)}
	spacing := grid(r, m, a, scale)
	heat := draw_heat_cells(r, m, a, scale)
	draw_sync(r, m, a, scale)
	for p, i in m.points {
		x, y := project(p, m.center, scale, a.w, a.h)
		draw_extent(r, p, x + a.x, y + a.y, scale, i == m.selected)
		if x < 0 || y < 0 || x > a.w || y > a.h || i == m.selected {continue}
		x += a.x; y += a.y
		if m.companions[i] {draw_heading(r, m, i, x, y)}
		draw_symbol(r, p, x, y, m.companions[i])
		if inside(a) && abs(x - desk.x) < 10 && abs(y - desk.y) < 10 {hovered = i + 1}
	}
	if m.selected >= 0 {
		p := m.points[m.selected]
		x, y := project(p, m.center, scale, a.w, a.h)
		if x >= 0 && x <= a.w && y >= 0 && y <= a.h {
			x += a.x; y += a.y
			draw_heading(r, m, m.selected, x, y)
			draw_symbol(r, p, x, y, true)
			if inside(a) && abs(x - desk.x) < 10 && abs(y - desk.y) < 10 {hovered = m.selected + 1}
			label := entity_name(p)
			lw := min(ui_width(label), max(1, a.w / 2 - 40))
			lx := x + 16 if x + lw + 36 < a.x + a.w else x - lw - 32
			dialog_rect(r, lx, y - 12, lw + 16, 24, Edge)
			ui_text(r, lx + 8, y - 9, label, Ink, false, lw)
		}
	}
	if desk.heat.enabled {heat_legend(r, a, heat)}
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
