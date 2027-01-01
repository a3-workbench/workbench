// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/sqf"
import "core:fmt"
import "core:os"
import "core:strings"
import sdl "vendor:sdl3"

script_dirty :: proc() -> bool {return script_view.dirty}

save_script_graph :: proc(v: ^Preview, s: ^Script_View) {
	g := sqf.Graph {
		filename = string(s.name.editor.data[:]),
		blocks   = s.blocks,
		audience = s.audience,
		offsets  = s.graph.offsets,
		entry    = s.graph.entry,
		pan      = s.graph.pan,
	}
	name, ok := sqf.save_graph(v.path, &g)
	if !ok {
		s.message = "Check the mission, .sqf name and single-line parameters (1024 bytes each)."
		return
	}
	defer delete(name)
	delete(s.notice)
	s.notice = fmt.aprintf("Saved %s beside the mission.", name)
	s.message = s.notice
	s.dirty = false
	s.confirm = false
}

choose_graph :: proc(s: ^Script_View) {
	if s.dirty {
		s.message = "Save first (Ctrl+Shift+S) or discard (Ctrl+Shift+D twice)."
		return
	}
	choose_file(desk.window)
}

open_graph :: proc(v: ^Preview, path: string) -> bool {
	if !replace_graph(v, &script_view, path) {return false}
	stop_input()
	desk.action = .None
	if desk.window != nil {begin_typing(desk.window)}
	return true
}

// Validate the complete document before releasing the current editor state.
replace_graph :: proc(v: ^Preview, s: ^Script_View, path: string) -> bool {
	if s.dirty {
		v.status = "Save or discard the current SQF graph first."
		s.message = v.status
		return false
	}
	if !strings.equal_fold(os.ext(v.path), ".sqm") || !os.is_file(v.path) {
		v.status = "Open a mission before loading an SQF graph."
		s.message = v.status
		return false
	}
	g, ok := sqf.load_graph(path)
	if !ok {
		v.status = "Invalid or unsupported SQF graph."
		s.message = v.status
		return false
	}
	defer sqf.destroy_graph(&g)
	release_script(s)
	s.initialized = true
	s.visible = true
	s.blocks = g.blocks
	g.blocks = nil
	s.audience = g.audience
	s.graph.offsets = g.offsets
	s.graph.pan, s.graph.entry = g.pan, g.entry
	script_input(&s.name.editor, g.filename)
	script_select(s, 0)
	script_refresh(s)
	s.dirty = false
	s.message = "Graph opened. Ctrl+Shift+S saves a new revision."
	return true
}

graph_shortcut :: proc(v: ^Preview, s: ^Script_View, k: sdl.KeyboardEvent) -> bool {
	ctrl := k.mod & sdl.KMOD_CTRL != {}
	shift := k.mod & sdl.KMOD_SHIFT != {}
	if ctrl && shift && k.scancode == .D {
		if !k.repeat && s.dirty {
			if s.confirm {close_script(); return true}
			s.confirm = true
			s.message = "Press Ctrl+Shift+D again to discard the graph and close."
		}
		return true
	}
	#partial switch k.scancode {
	case .LCTRL, .RCTRL, .LSHIFT, .RSHIFT:
		return false
	}
	s.confirm = false
	if !ctrl {return false}
	if k.scancode == .O {if !k.repeat {choose_graph(s)}; return true}
	if shift && k.scancode == .S {if !k.repeat {save_script_graph(v, s)}; return true}
	return false
}
