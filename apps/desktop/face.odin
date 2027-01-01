// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/face"
import "../../core/input"
import "../../core/library"
import "../../core/paa"
import "../../core/texture"
import "core:fmt"
import "core:os"
import "core:strings"
import sdl "vendor:sdl3"

Face_Templates := [?]string{"white_01", "greek_01", "african_01", "asian_01", "persian_01"}
Face_Palette := [?]int {
	0x1d201e,
	0x465336,
	0x808559,
	0xbda272,
	0x694537,
	0x813326,
	0xe9e2d0,
	0x364d68,
}

face_editor: struct {
	active, painting, mirror, erase, dirty, confirm, refresh, base_changed: bool,
	pointer, last:                                                          [2]int,
	radius, opacity, swatch, reference:                                     int,
	layer:                                                                  face.Layer,
	base:                                                                   paa.Image,
	background, overlay:                                                    ^sdl.Texture,
	output, status, source:                                                 string,
}

close_face :: proc() {
	f := &face_editor
	face.destroy(&f.layer)
	delete(f.base.pixels)
	delete(f.output)
	delete(f.status)
	delete(f.source)
	if f.background != nil {sdl.DestroyTexture(f.background)}
	if f.overlay != nil {sdl.DestroyTexture(f.overlay)}
	f^ = {}
}

face_message :: proc(text: string) {
	next := strings.clone(text)
	delete(face_editor.status)
	face_editor.status = next
}

face_template :: proc(index: int) {
	f := &face_editor
	delete(f.source)
	f.source = ""
	delete(f.base.pixels)
	f.base = {}
	f.reference = index % len(Face_Templates)
	f.base_changed = true
	path := fmt.tprintf("a3/characters_f/heads/data/m_%s_co.paa", Face_Templates[f.reference])
	img, ok := library.read_texture(&game_icons.index, path, face.Side)
	if !ok || img.width != face.Side || img.height != face.Side {
		delete(img.pixels)
		face_message("Drop a square PNG, JPEG or PAA to use as your base.")
		return
	}
	f.base = img
	face_message("Reference only. Export saves your paint as a transparent PNG.")
}

face_source :: proc(src: paa.Image, path: string) {
	base, ok := face.resize(src)
	if !ok {face_message("Choose a square face texture."); return}
	f := &face_editor
	delete(f.base.pixels)
	f.base = base
	delete(f.source)
	f.source = strings.clone(os.base(path))
	f.base_changed = true
	if f.output == "" {f.output = strings.clone(os.dir(path))}
	face_message("Custom base. PNG and JPEG include your texture and paint.")
}

open_face :: proc(v: ^Preview) {
	f := &face_editor
	if f.active {return}
	f.active = true
	f.radius = 10
	f.opacity = 80
	f.layer = face.init()
	f.refresh = true
	if v.path != "" {f.output = strings.clone(os.dir(v.path))}
	if len(v.source.pixels) != 0 && v.source.width == v.source.height {
		face_source(v.source, v.path)
	} else {face_template(0)}
}

face_import :: proc(path: string) {
	lower := strings.to_lower(path, context.temp_allocator)
	if strings.has_suffix(lower, ".jpg") || strings.has_suffix(lower, ".jpeg") {
		data, valid := input.read(path, 32 << 20)
		if !valid {face_message("Cannot read JPEG (32 MiB limit)."); return}
		defer delete(data)
		img, ok := face.load_jpeg(data)
		if !ok {face_message("Expected a square JPEG up to 4096 px."); return}
		defer delete(img.pixels)
		face_source(img, path)
		return
	}
	img, msg := texture.load(path)
	if msg != "" {face_message(msg); return}
	defer delete(img.pixels)
	face_source(img, path)
}

face_pick :: proc(path: string) {
	if !choosing_folder() {face_import(path); return}
	delete(face_editor.output)
	face_editor.output = strings.clone(path)
	face_message(path)
}

face_export :: proc(jpg: bool) {
	f := &face_editor
	if f.output == "" {face_message("Select an output folder first."); return}
	custom := paa.Image{}
	prefix := "face-paint"
	if f.source != "" {custom = f.base; prefix = "face"}
	if jpg &&
	   f.source ==
		   "" {face_message("JPEG requires a custom base. Use PNG for a paint layer."); return}
	encoded, ok := face.encode(&f.layer, custom, jpg)
	if !ok {face_message("Could not encode the texture."); return}
	defer delete(encoded)
	suffix := ".jpg" if jpg else ".png"
	for n in 0 ..< 1000 {
		name := fmt.tprintf("%s%s", prefix, suffix)
		if n != 0 {name = fmt.tprintf("%s-%d%s", prefix, n, suffix)}
		path, err := os.join_path({f.output, name}, context.temp_allocator)
		if err != nil {face_message("Choose a valid output folder."); return}
		if os.exists(path) {continue}
		if msg := texture.write_new(path, encoded[:]); msg != "" {face_message(msg); return}
		f.dirty = false
		face_message(fmt.tprintf("Saved %s   (%d KiB)", path, (len(encoded) + 1023) / 1024))
		return
	}
	face_message("No free filename in output folder.")
}

face_request_close :: proc() {
	if face_editor.dirty && !face_editor.confirm {
		face_editor.confirm = true
		face_message("Unsaved paint. Close again to discard it.")
		return
	}
	close_face()
}

face_action :: proc(i: int) {
	f := &face_editor
	if i != 0 {f.confirm = false}
	switch i {
	case 0:
		face_request_close()
	case 1:
		choose_file(desk.window)
	case 2:
		face_template(f.reference + 1)
	case 3, 4:
		f.radius = clamp(f.radius + (1 if i == 4 else -1), 1, 64)
	case 5, 6:
		f.opacity = clamp(f.opacity + (10 if i == 6 else -10), 10, 100)
	case 7:
		f.mirror = !f.mirror
	case 8:
		f.erase = !f.erase
	case 9, 10:
		if face.step(&f.layer, i == 10) {f.refresh = true; f.dirty = true}
	case 11:
		face.remember(&f.layer); for &pixel in f.layer.pixels {pixel = 0}; f.refresh = true
		f.dirty = true
	case 12:
		choose_file(desk.window, false, true)
	case 13, 14:
		face_export(i == 14)
	}
}

face_paint :: proc(x, y: int, start: bool) {
	f := &face_editor
	b := face_canvas()
	if x < b.x || x >= b.x + b.w || y < b.y || y >= b.y + b.h {f.painting = false; return}
	p := [2]int{(x - b.x) * face.Side / b.w, (y - b.y) * face.Side / b.h}
	if start {
		face.remember(&f.layer)
		f.painting = true
		f.last = p
		f.confirm = false
	}
	rgb := Face_Palette[f.swatch]
	col := [4]u8{u8(rgb >> 16), u8(rgb >> 8), u8(rgb), u8(f.opacity * 255 / 100)}
	if f.erase {col = {}}
	face.stroke(&f.layer, f.last, p, f.radius, col, f.mirror)
	f.last = p
	f.refresh = true
	f.dirty = true
}

face_event :: proc(v: ^Preview, r: ^sdl.Renderer, e: ^sdl.Event) -> bool {
	f := &face_editor
	if !f.active {return false}
	#partial switch e.type {
	case .KEY_DOWN:
		ctrl := e.key.mod & sdl.KMOD_CTRL != {}
		if e.key.repeat {return true}
		#partial switch e.key.scancode {
		case .ESCAPE:
			face_request_close()
		case .Z:
			if ctrl {face_action(9)}
		case .Y:
			if ctrl {face_action(10)}
		case .S:
			if ctrl {face_action(13)}
		case .O:
			if ctrl {face_action(1)}
		case .E:
			face_action(8)
		case .M:
			face_action(7)
		}
	case .MOUSE_BUTTON_DOWN:
		if e.button.button != sdl.BUTTON_LEFT ||
		   !sdl.ConvertEventToRenderCoordinates(r, e) {return true}
		x, y := int(e.button.x), int(e.button.y)
		for _, i in Face_Labels {
			b := face_region(i)
			if x >= b.x && x < b.x + b.w && y >= b.y && y < b.y + b.h {face_action(i); return true}
		}
		if y >= 144 && y < 170 && x >= desk.w - 246 && x < desk.w - 22 {
			f.swatch = (x - (desk.w - 246)) / 28
			f.erase = false
		} else {face_paint(x, y, true)}
	case .MOUSE_MOTION:
		if sdl.ConvertEventToRenderCoordinates(r, e) {
			f.pointer = {int(e.motion.x), int(e.motion.y)}
			if f.painting {face_paint(f.pointer.x, f.pointer.y, false)}
		}
	case .MOUSE_BUTTON_UP, .WINDOW_FOCUS_LOST:
		f.painting = false
	case .MOUSE_WHEEL:
		f.radius = clamp(f.radius + int(e.wheel.y), 1, 64)
	case .DROP_FILE:
		face_import(string(e.drop.data))
	case .QUIT, .WINDOW_CLOSE_REQUESTED:
		if !f.dirty || f.confirm {return false}
		face_request_close()
	case .TEXT_INPUT, .KEY_UP:
	case:
		return false
	}
	return true
}
