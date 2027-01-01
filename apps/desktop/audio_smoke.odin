// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/audio"
import "../../core/input"
import "core:fmt"
import "core:os"
import sdl "vendor:sdl3"

audio_smoke :: proc(v: ^Preview, r: ^sdl.Renderer) -> bool {
	w, _, ok := display_size(r)
	if !ok || w < 160 || v.sound.duration < 10 {return false}
	for i in 0 ..< 3 {
		e: sdl.Event
		x := f32(40 + (w - 80) * (3 - i) / 4)
		if i == 1 {
			e.type = .MOUSE_MOTION
			e.motion.x = x
			e.motion.y = 200
		} else {
			e.type = .MOUSE_BUTTON_DOWN if i == 0 else .MOUSE_BUTTON_UP
			e.button.button = sdl.BUTTON_LEFT
			e.button.x = x
			e.button.y = 200
		}
		preview_event(v, r, &e)
	}
	for code in ([3]sdl.Scancode{.M, .N, .DOWN}) {
		e: sdl.Event
		e.type = .KEY_DOWN
		e.key.scancode = code
		preview_event(v, r, &e)
	}
	edit := v.sound.edit
	if !v.texture_dirty ||
	   v.sound.dragging ||
	   !edit.mono ||
	   !edit.normalize ||
	   edit.gain_db != -1 ||
	   edit.start_ms < 1 ||
	   edit.end_ms <= edit.start_ms ||
	   !draw_preview(v, r) {return false}
	dir, err := os.make_directory_temp("", "a3wb-wave-", context.temp_allocator)
	if err != nil {return false}
	defer os.remove_all(dir)
	stem := fmt.tprintf("%s/clip", dir)
	if !audio_export(v, stem) || !audio_export(v, stem) || v.texture_dirty {return false}
	data, read := input.read(fmt.tprintf("%s-edit-2.wav", stem), 256 << 20)
	if !read {return false}
	defer delete(data)
	clip, valid := audio.decode(data)
	expected := edit.end_ms * v.sound.clip.rate / 1000 - edit.start_ms * v.sound.clip.rate / 1000
	return valid && clip.channels == 1 && len(clip.pcm) == 2 * expected && draw_preview(v, r)
}
