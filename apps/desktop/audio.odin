// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/audio"
import "../../core/input"
import "core:fmt"
import "core:os"
import "core:strings"
import sdl "vendor:sdl3"

Audio_View :: struct {
	active, dragging: bool,
	data:             []byte,
	clip:             audio.Clip,
	peaks:            [][2]int,
	edit:             audio.Edit,
	anchor, duration: int,
}

destroy_audio :: proc(a: ^Audio_View) {
	delete(a.data)
	delete(a.peaks)
	a^ = {}
}

open_audio :: proc(v: ^Preview, path: string) -> bool {
	data, ok := input.read(path, 256 << 20)
	if !ok {v.status = "Cannot read WAV (256 MiB limit)."; return false}
	clip, valid := audio.decode(data)
	if !valid {delete(data); v.status = "Expected mono or stereo PCM16 WAV."; return false}
	name := strings.clone(path)
	destroy_preview(v)
	v.path = name
	frames := len(clip.pcm) / (2 * clip.channels)
	a := &v.sound
	a.active = true
	a.data = data
	a.clip = clip
	a.duration = (frames * 1000 + clip.rate - 1) / clip.rate
	// Bin once, preserving both extremes in each channel even for brief transients.
	bins := min(8192, frames)
	a.peaks = make([][2]int, bins * clip.channels)
	for b in 0 ..< bins {
		for i in b * frames / bins ..< (b + 1) * frames / bins {
			for c in 0 ..< clip.channels {
				value := audio.sample(clip.pcm[2 * (i * clip.channels + c):], false)
				p := &a.peaks[b * clip.channels + c]
				p.x = min(p.x, value)
				p.y = max(p.y, value)
			}
		}
	}
	desk.welcome = false
	return true
}

audio_export :: proc(v: ^Preview, stem: string) -> bool {
	// Use the displayed snapshot even if the disk file changed during editing.
	wav, ok := audio.render(v.sound.data, v.sound.edit)
	if !ok {v.status = "Selection contains no samples."; return false}
	defer delete(wav)
	for i in 1 ..= 999 {
		path := fmt.tprintf("%s-edit-%d.wav", stem, i)
		if os.exists(path) {continue}
		if msg := audio.write_new(path, wav); msg != "" {v.status = msg; return false}
		delete(v.exported)
		v.exported = fmt.aprintf("Saved %s", os.base(path))
		v.status = v.exported
		v.texture_dirty = false
		return true
	}
	v.status = "No free WAV filename beside the source."
	return false
}

audio_time :: proc(a: ^Audio_View, x, w: int) -> int {
	return clamp(x - 40, 0, w - 80) * a.duration / (w - 80)
}

audio_range :: proc(a: ^Audio_View, position: int) {
	if position == a.anchor {return}
	a.edit.start_ms = min(a.anchor, position)
	stop := max(a.anchor, position)
	a.edit.end_ms = 0 if stop == a.duration else stop
}

audio_action :: proc(v: ^Preview, index: int) {
	edit := &v.sound.edit
	switch index {
	case 0:
		choose_file(desk.window)
	case 1:
		edit.normalize = !edit.normalize
	case 2:
		edit.mono = !edit.mono
	case 3:
		edit.gain_db = max(-96, edit.gain_db - 1)
	case 4:
		edit.gain_db = min(24, edit.gain_db + 1)
	case 5:
		edit^ = {}
	case 6:
		audio_export(v, v.path[:len(v.path) - 4])
	}
}

audio_event :: proc(v: ^Preview, r: ^sdl.Renderer, e: ^sdl.Event) {
	a := &v.sound
	before := a.edit
	w, h, ok := display_size(r)
	if !ok || w < 100 {return}
	#partial switch e.type {
	case .KEY_DOWN:
		ctrl := e.key.mod & sdl.KMOD_CTRL != {}
		#partial switch e.key.scancode {
		case .O:
			if ctrl && !e.key.repeat {audio_action(v, 0)}
		case .S:
			if ctrl && !e.key.repeat {audio_action(v, 6)}
		case .A:
			if ctrl {a.edit.start_ms = 0; a.edit.end_ms = 0}
		case .N:
			if !ctrl && !e.key.repeat {audio_action(v, 1)}
		case .M:
			if !ctrl && !e.key.repeat {audio_action(v, 2)}
		case .DOWN:
			audio_action(v, 3)
		case .UP:
			audio_action(v, 4)
		}
	case .MOUSE_BUTTON_DOWN:
		if e.button.button != sdl.BUTTON_LEFT ||
		   !sdl.ConvertEventToRenderCoordinates(r, e) {return}
		x, y := int(e.button.x), int(e.button.y)
		if y >= 36 && y < 76 {
			for btn, i in Audio_Buttons {
				if x >= btn.x && x < btn.x + btn.width {audio_action(v, i); break}
			}
		} else if x >= 40 && x < w - 40 && y >= 138 && y < h - 98 {
			a.dragging = true
			a.anchor = audio_time(a, x, w)
		}
	case .MOUSE_MOTION:
		if a.dragging && sdl.ConvertEventToRenderCoordinates(r, e) {
			audio_range(a, audio_time(a, int(e.motion.x), w))
		}
	case .MOUSE_BUTTON_UP:
		if a.dragging && e.button.button == sdl.BUTTON_LEFT {
			if sdl.ConvertEventToRenderCoordinates(
				r,
				e,
			) {audio_range(a, audio_time(a, int(e.button.x), w))}
			a.dragging = false
		}
	case .WINDOW_FOCUS_LOST:
		a.dragging = false
	}
	if before != a.edit {
		v.texture_dirty = a.edit != audio.Edit{}
		v.status = ""
	}
}
