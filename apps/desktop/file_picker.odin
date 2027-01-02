// SPDX-License-Identifier: MPL-2.0
package main

import "core:strings"
import "core:sync"
import sdl "vendor:sdl3"

// SDL keeps the filters until the asynchronous callback. Both the filters and
// the single pending path outlive the window. Queued events own no pointers.
@(private = "file")
picker_filters := [?]sdl.DialogFileFilter {
	{"Workbench files", "sqm;paa;png;a3dialog;obj;fbx;p3d;wav;toml;rpt;a3graph"},
	{"Arma 3 missions", "sqm"},
	{"Textures", "paa;png"},
	{"3D models", "obj;fbx;p3d"},
	{"PCM audio", "wav"},
	{"Dialog layouts", "a3dialog"},
	{"HEMTT project", "toml"},
	{"Face textures", "jpg;jpeg;png;paa"},
	{"Arma reports", "rpt"},
	{"Visual SQF graphs", "a3graph"},
	{"All files", "*"},
}

@(private = "file")
picker: struct {
	message:  u32,
	create:   bool,
	folder:   bool,
	play_mod: bool,
	busy:     bool,
	// Covers even a 32,767-code-unit Windows path encoded as UTF-8.
	bytes:    [128 * 1024]u8,
}

// Call from the main thread. Duplicate requests are ignored until consumed.
choose_file :: proc(
	window: ^sdl.Window,
	create := false,
	folder := false,
	report := false,
	play_mod := false,
	mod_folder := false,
) {
	if sync.atomic_load(&picker.busy) {return}
	if picker.message == 0 {
		picker.message = sdl.RegisterEvents(1)
		if picker.message == 0 {
			sdl.LogError(0, "Cannot register file picker event: %s", sdl.GetError())
			return
		}
	}
	mod_selector.picking = mod_folder
	picker.play_mod = play_mod
	picker.create = create
	picker.folder = folder
	sync.atomic_store(&picker.busy, true)
	if folder {sdl.ShowOpenFolderDialog(picker_callback, nil, window, nil, false); return}
	if create {
		sdl.ShowSaveFileDialog(picker_callback, nil, window, &picker_filters[1], 1, "mission.sqm")
		return
	}
	if report {
		sdl.ShowOpenFileDialog(picker_callback, nil, window, &picker_filters[8], 1, nil, false)
		return
	}
	sdl.ShowOpenFileDialog(
		picker_callback,
		nil,
		window,
		raw_data(picker_filters[:]),
		len(picker_filters),
		nil,
		false,
	)
}

// SDL can invoke this on a foreign thread. Copy the borrowed UTF-8 bytes
// before returning. SDL_PushEvent hands the result to the main thread.
@(private = "file")
picker_callback :: proc "c" (_: rawptr, files: [^]cstring, _: i32) {
	event: sdl.Event
	event.type = sdl.EventType(picker.message)
	if files == nil {
		sdl.LogError(0, "Cannot open file dialog: %s", sdl.GetError())
	} else if files[0] != nil {
		n := sdl.strnlen(files[0], len(picker.bytes))
		if n < len(picker.bytes) {
			sdl.memcpy(&picker.bytes[0], rawptr(files[0]), n)
			event.user.code = i32(n)
		} else {
			sdl.LogError(0, "Selected file path exceeds the editor limit")
		}
	}
	if !sdl.PushEvent(&event) {
		sync.atomic_store(&picker.busy, false)
	}
}

// Delete the returned path after processing it. A cancellation or failure
// produces an empty path and leaves the current document unchanged.
picker_result :: proc(event: ^sdl.Event) -> (path: string, handled: bool) {
	if picker.message == 0 || u32(event.type) != picker.message {return "", false}
	if !sync.atomic_load(&picker.busy) {return "", true}
	defer sync.atomic_store(&picker.busy, false)
	n := int(event.user.code)
	if n <= 0 || n >= len(picker.bytes) {return "", true}
	return strings.clone(string(picker.bytes[:n])), true
}
creating_mission :: proc() -> bool {return picker.create}
choosing_folder :: proc() -> bool {return picker.folder}

choosing_play_mod :: proc() -> bool {return picker.play_mod}
