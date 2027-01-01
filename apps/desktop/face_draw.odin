// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/face"
import "core:fmt"
import "core:math"
import "core:os"
import sdl "vendor:sdl3"

Face_Labels :: [?]string {
	"Close",
	"Import",
	"Reference",
	"-",
	"+",
	"-",
	"+",
	"Mirror",
	"Eraser",
	"Undo",
	"Redo",
	"Clear",
	"Output folder",
	"PNG",
	"JPEG",
}

face_canvas :: proc() -> Region {
	w, h := desk.w - 268, desk.h - 84
	side := max(1, min(w - 28, h - 28))
	return {(w - side) / 2, 46 + (h - side) / 2, side, side}
}

face_region :: proc(i: int) -> Region {
	x := desk.w - 246
	switch i {
	case 0:
		return {desk.w - 85, 8, 70, 30}
	case 1, 2:
		return {x + (i - 1) * 114, 78, 108, 30}
	case 3, 4:
		return {x + 150 + (i - 3) * 38, 188, 34, 30}
	case 5, 6:
		return {x + 150 + (i - 5) * 38, 226, 34, 30}
	case 7, 8:
		return {x + (i - 7) * 114, 270, 108, 30}
	case 9, 10, 11:
		return {x + (i - 9) * 76, 308, 70, 30}
	case 12:
		return {x, desk.h - 185, 222, 30}
	case 13, 14:
		return {x + (i - 13) * 114, desk.h - 100, 108, 34}
	}
	return {}
}

face_upload :: proc(r: ^sdl.Renderer, slot: ^^sdl.Texture, pixels: []u8) {
	if len(pixels) != face.Bytes {
		if slot^ != nil {sdl.DestroyTexture(slot^); slot^ = nil}
		return
	}
	if slot^ == nil {
		slot^ = sdl.CreateTexture(r, .RGBA32, .STREAMING, face.Side, face.Side)
		if slot^ == nil {return}
		sdl.SetTextureScaleMode(slot^, .LINEAR)
		sdl.SetTextureBlendMode(slot^, sdl.BLENDMODE_BLEND)
	}
	if !sdl.UpdateTexture(
		slot^,
		nil,
		raw_data(pixels),
		face.Side * 4,
	) {face_message("Cannot update face preview.")}
}

draw_face :: proc(r: ^sdl.Renderer) {
	f := &face_editor
	if !f.active {return}
	if f.base_changed {face_upload(r, &f.background, f.base.pixels); f.base_changed = false}
	if f.refresh {face_upload(r, &f.overlay, f.layer.pixels); f.refresh = false}
	b := face_canvas()
	x := desk.w - 246
	dialog_rect(r, 0, 0, desk.w, desk.h, Edge)
	dialog_rect(r, 0, 0, desk.w, 46, Pane)
	dialog_rect(r, x - 22, 47, 268, desk.h - 86, Pane)
	dialog_rect(r, 0, desk.h - 38, desk.w, 38, Pane)
	ui_text(r, 18, 14, "Face paint", Ink, true)
	source := f.source
	if source == "" {source = fmt.tprintf("Reference %d    ·    Paint layer", f.reference + 1)}
	ui_text(r, 142, 14, source, Soft, false, desk.w - 236)
	dialog_rect(r, b.x - 1, b.y - 1, b.w + 2, b.h + 2, Border, true)
	dest := sdl.FRect{f32(b.x), f32(b.y), f32(b.w), f32(b.h)}
	if f.background != nil {sdl.RenderTexture(r, f.background, nil, &dest)}
	if f.overlay != nil {sdl.RenderTexture(r, f.overlay, nil, &dest)}
	face_cursor(r, b)
	ui_text(r, x, 54, "Base texture", Ink, true)
	ui_text(r, x, 118, "Paint", Ink, true)
	for rgb, i in Face_Palette {
		sx := x + 28 * i
		if i == f.swatch && !f.erase {dialog_rect(r, sx - 2, 142, 28, 28, Accent, true)}
		dialog_rect(r, sx, 144, 24, 24, rgb)
	}
	ui_text(r, x, 194, fmt.tprintf("Radius   %d px", f.radius), Soft)
	ui_text(r, x, 232, fmt.tprintf("Opacity   %d%%", f.opacity), Soft)
	ui_text(r, x, desk.h - 211, "Export   512 × 512", Ink, true)
	name := os.base(f.output) if f.output != "" else "Choose a destination"
	ui_text(r, x, desk.h - 143, name, Soft, false, 222)
	for label, i in Face_Labels {
		a := face_region(i)
		selected := i == 7 && f.mirror || i == 8 && f.erase
		muted :=
			i == 14 && f.source == "" ||
			i == 9 && f.layer.cursor == 0 ||
			i == 10 && f.layer.cursor == f.layer.count
		dialog_rect(r, a.x, a.y, a.w, a.h, Chosen if selected else Edge)
		ui_text(
			r,
			a.x + (a.w - ui_width(label)) / 2,
			a.y + (a.h - 18) / 2,
			label,
			Dim if muted else Ink,
		)
	}
	ui_text(r, 16, desk.h - 28, f.status, Soft, false, desk.w - 32)
}

face_cursor :: proc(r: ^sdl.Renderer, b: Region) {
	f := &face_editor
	x, y := f.pointer.x, f.pointer.y
	if x < b.x || y < b.y || x >= b.x + b.w || y >= b.y + b.h {return}
	sdl.SetRenderClipRect(r, &sdl.Rect{i32(b.x), i32(b.y), i32(b.w), i32(b.h)})
	defer sdl.SetRenderClipRect(r, nil)
	for cx, i in ([2]int{x, 2 * b.x + b.w - 1 - x}) {
		if i == 1 && !f.mirror {return}
		for value, pass in ([2]u8{16, 250}) {
			sdl.SetRenderDrawColor(r, value, value, value, 255)
			radius := max(1, f32(f.radius * b.w) / face.Side) + f32(1 - pass)
			points: [33]sdl.FPoint
			for &p, j in points {
				a := f32(j) * math.PI / 16
				p = {f32(cx) + radius * math.cos(a), f32(y) + radius * math.sin(a)}
			}
			sdl.RenderLines(r, &points[0], len(points))
		}
	}
}
