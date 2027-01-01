// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/texture"
import "core:os"
import "core:strings"
import "core:testing"
import sdl "vendor:sdl3"

// Run separately against a read-only game install.
@(test)
installed_face_paint :: proc(t: ^testing.T) {
	root := os.get_env("A3WB_TEST_ALTIS", context.temp_allocator)
	if root == "" {return}
	out, err := os.make_directory_temp("", "face-", context.temp_allocator)
	testing.expect(t, err == nil)
	if err != nil {return}
	defer os.remove_all(out)
	surface := sdl.CreateSurface(640, 600, .RGBA32)
	testing.expect(t, surface != nil)
	if surface == nil {return}
	defer sdl.DestroySurface(surface)
	r := sdl.CreateSoftwareRenderer(surface)
	testing.expect(t, r != nil)
	if r == nil {return}
	defer sdl.DestroyRenderer(r)
	load_game_icons(r, root)
	defer destroy_game_icons()
	w, h := desk.w, desk.h
	desk.w, desk.h = 640, 600
	defer {desk.w, desk.h = w, h}
	v: Preview
	open_face(&v)
	defer close_face()
	face_editor.output = strings.clone(out)
	for name, i in Face_Templates {
		face_template(i)
		testing.expect(t, face_editor.base.width == 512, name)
		draw_face(r)
		sdl.RenderPresent(r)
	}
	b := face_canvas()
	e: sdl.Event
	e.type = .MOUSE_BUTTON_DOWN
	e.button.button = sdl.BUTTON_LEFT
	e.button.x = f32(b.x)
	e.button.y = f32(b.y)
	testing.expect(t, face_event(&v, r, &e))
	e.type = .MOUSE_MOTION
	e.motion.x = f32(b.x + 12)
	e.motion.y = f32(b.y)
	testing.expect(t, face_event(&v, r, &e))
	draw_face(r)
	e.type = .MOUSE_BUTTON_UP
	testing.expect(t, face_event(&v, r, &e))
	testing.expect(t, !face_editor.painting && face_editor.dirty)
	face_export(false)
	face_export(false)
	path, _ := os.join_path({out, "face-paint.png"}, context.temp_allocator)
	next, _ := os.join_path({out, "face-paint-1.png"}, context.temp_allocator)
	testing.expect(t, os.exists(path) && os.exists(next))
	img, msg := texture.load(path)
	defer delete(img.pixels)
	testing.expect(t, msg == "")
	if msg == "" {
		testing.expect(t, img.pixels[3] > 0)
		testing.expect(t, img.pixels[len(img.pixels) - 1] == 0)
	}
	face_source({1, 1, []u8{105, 91, 64, 255}}, "sample.png")
	face_export(true)
	jpg, _ := os.join_path({out, "face.jpg"}, context.temp_allocator)
	face_import(jpg)
	testing.expect_value(t, face_editor.source, "face.jpg")
}
