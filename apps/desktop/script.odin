// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/sqf"
import "core:strings"
import sdl "vendor:sdl3"

Script_View :: struct {
	initialized, dirty, confirm: bool,
	notice:                      string,
	category:                    sqf.Category,
	collapsed, searching:        bool,
	library_scroll:              int,
	filter:                      Attribute_Panel,
	flow:                        sqf.Plan,
	graph:                       Script_Graph,
	visible, filename:           bool,
	row, code_scroll:            int,
	blocks:                      [dynamic]sqf.Block,
	audience:                    sqf.Audience,
	editor, name:                Attribute_Panel,
	message, source:             string,
}

script_view: Script_View
script_audiences := [sqf.Audience]string {
	.Client = "Clients",
	.Server = "Server",
	.All    = "All machines",
}

script_open :: proc() -> bool {return script_view.visible}

hide_script :: proc() {
	if script_open() && desk.window != nil {end_typing(desk.window)}
	script_view.confirm = false
	script_view.graph.drag = .None
	script_view.visible = false
}

close_script :: proc() {
	hide_script()
	release_script(&script_view)
}

release_script :: proc(s: ^Script_View) {
	for block in s.blocks {delete(block.value)}
	delete(s.blocks)
	delete(s.notice)
	delete(s.source)
	delete(s.editor.editor.data)
	delete(s.name.editor.data)
	delete(s.filter.editor.data)
	s^ = {}
}

open_script :: proc(v: ^Preview) {
	stop_input()
	desk.action = .None
	s := &script_view
	if !s.initialized {
		s.initialized = true
		script_input(&s.name.editor, "sequence.sqf")
		script_add(s, .Hint)
		s.dirty = false
	}
	s.visible = true
	s.message = ""
	if len(s.name.editor.data) == 0 {s.filename = true}
	if desk.window != nil {begin_typing(desk.window)}
}

script_input :: proc(b: ^Attribute_Input, value: string) {
	clear(&b.data)
	append(&b.data, ..transmute([]u8)value)
	b.mark = 0
	b.caret = len(b.data)
}

script_refresh :: proc(s: ^Script_View) {
	s.dirty = true
	delete(s.source)
	s.flow = sqf.plan(s.blocks[:])
	s.source, _ = sqf.generate(s.blocks[:], s.audience)
	s.message = ""
	s.code_scroll = 0
}

script_select :: proc(s: ^Script_View, index: int) {
	s.row = clamp(index, 0, max(0, len(s.blocks) - 1))
	s.filename = false
	s.searching = false
	s.editor.searching = false
	if len(s.blocks) >
	   0 {script_input(&s.editor.editor, s.blocks[s.row].value)} else {script_input(&s.editor.editor, "")}
	s.message = ""
}

script_add :: proc(s: ^Script_View, kind: sqf.Kind) {
	pair := sqf.starts_scope(kind)
	n := 2 if pair else 1
	if len(s.blocks) + n > 128 {s.message = "Sequence limit reached."; return}
	at := min(s.row + 1, len(s.blocks))
	for _ in 0 ..< n {
		append(&s.blocks, sqf.Block{})
		for j := len(s.blocks) - 1; j > at; j -= 1 {
			s.blocks[j] = s.blocks[j - 1]
			s.graph.offsets[j] = s.graph.offsets[j - 1]
		}
		s.graph.offsets[at] = {}
	}
	s.blocks[at] = {kind, strings.clone(sqf.library[kind].initial)}
	if pair {s.blocks[at + 1] = {.End, ""}}
	script_select(s, at)
	script_refresh(s)
}

script_editable :: proc(s: ^Script_View) -> bool {
	return len(s.blocks) > 0 && sqf.library[s.blocks[s.row].kind].arg != .None
}

script_reorder :: proc(s: ^Script_View, delta: int) {
	if len(s.blocks) == 0 {return}
	if delta == 0 {
		delete(s.blocks[s.row].value)
		ordered_remove(&s.blocks, s.row)
		for j in s.row ..< len(s.blocks) {s.graph.offsets[j] = s.graph.offsets[j + 1]}
		script_select(s, s.row)
	} else {
		idx := clamp(s.row + delta, 0, len(s.blocks) - 1)
		s.blocks[s.row], s.blocks[idx] = s.blocks[idx], s.blocks[s.row]
		s.graph.offsets[s.row], s.graph.offsets[idx] = s.graph.offsets[idx], s.graph.offsets[s.row]
		script_select(s, idx)
	}
	script_refresh(s)
}

script_edit :: proc(s: ^Script_View) {
	if s.filename || !script_editable(s) {return}
	block := &s.blocks[s.row]
	next := string(s.editor.editor.data[:])
	if next != block.value {
		delete(block.value)
		block.value = strings.clone(next)
		script_refresh(s)
	}
	if !sqf.valid(block^) {s.message = "Invalid value. Check the range or length."}
}

script_save :: proc(v: ^Preview, s: ^Script_View) {
	name := string(s.name.editor.data[:])
	if sqf.export_file(v.path, name, s.blocks[:], s.audience) {
		s.message = "Saved beside the mission."
	} else {s.message = "Check mission, steps and unused .sqf filename."}
}

script_copy :: proc(s: ^Script_View) {
	if s.source == "" {s.message = "Add valid steps first."; return}
	text := strings.clone_to_cstring(s.source)
	defer delete(text)
	s.message = "Copied SQF." if sdl.SetClipboardText(text) else "Clipboard unavailable."
}

script_key :: proc(v: ^Preview, s: ^Script_View, k: sdl.KeyboardEvent, g: Script_Layout) {
	if graph_shortcut(v, s, k) {return}
	ctrl := k.mod & sdl.KMOD_CTRL != {}
	if ctrl && k.scancode == .F {
		s.searching = true
		s.filter.editor.mark = 0
		s.filter.editor.caret = len(s.filter.editor.data)
		return
	}
	if s.searching {
		if k.scancode == .ESCAPE || k.scancode == .TAB {s.searching = false; return}
		if k.scancode == .RETURN || k.scancode == .KP_ENTER {
			for spec, kind in sqf.library {
				if script_match(
					spec,
					string(s.filter.editor.data[:]),
				) {script_add(s, kind); reveal_node(s, g); return}
			}
			return
		}
		if k.scancode == .UP || k.scancode == .DOWN {return}
		attribute_key(v, &s.filter, k, g.rows)
		s.library_scroll = 0
		return
	}
	switch {
	case k.scancode == .ESCAPE:
		hide_script(); return
	case ctrl && k.scancode == .S:
		script_save(v, s); return

	case ctrl && k.scancode == .UP:
		script_reorder(s, -1)
	case ctrl && k.scancode == .DOWN:
		script_reorder(s, 1)
	case ctrl && k.scancode == .DELETE:
		script_reorder(s, 0)
	case k.scancode == .UP:
		script_select(s, s.row - 1)
	case k.scancode == .DOWN || k.scancode == .RETURN:
		script_select(s, s.row + 1)
	case k.scancode == .TAB:
		s.filename = !s.filename

		return
	case k.scancode == .KP_ENTER || k.scancode == .PAGEUP || k.scancode == .PAGEDOWN:
		return
	case:
		if !s.filename && !script_editable(s) {return}
		if s.filename &&
		   (k.scancode == .BACKSPACE ||
				   k.scancode == .DELETE ||
				   ctrl && (k.scancode == .X || k.scancode == .V)) {s.dirty = true}
		attribute_key(v, &s.name if s.filename else &s.editor, k, g.rows)
		script_edit(s)
		return
	}
	reveal_node(s, g)
}

script_event :: proc(v: ^Preview, e: ^sdl.Event, x, y: int) -> bool {
	if !script_open() {return false}
	s := &script_view
	g := script_layout(desk.w, desk.h)
	#partial switch e.type {
	case .KEY_DOWN:
		s.graph.drag = .None
		script_key(v, s, e.key, g)
	case .TEXT_INPUT:
		s.confirm = false
		if s.searching {attribute_edit(&s.filter, string(e.text.text)); s.library_scroll = 0; return true}
		if !s.filename && !script_editable(s) {return true}
		if s.filename {s.dirty = true}
		attribute_edit(&s.name if s.filename else &s.editor, string(e.text.text))
		script_edit(s)
	case .MOUSE_MOTION:
		desk.x, desk.y = int(e.motion.x), int(e.motion.y)
		drag_graph(s, g, desk.x, desk.y)
	case .MOUSE_BUTTON_UP:
		if s.graph.drag == .Wire ||
		   s.graph.drag == .First {connect_node(s, g, int(e.button.x), int(e.button.y))}
		s.graph.drag = .None
	case .WINDOW_FOCUS_LOST:
		s.confirm = false
		s.graph.drag = .None
	case .MOUSE_BUTTON_DOWN:
		s.confirm = false
		desk.x, desk.y = int(e.button.x), int(e.button.y)
		if e.button.button == sdl.BUTTON_LEFT {script_click(v, s, g)}
		if e.button.button == sdl.BUTTON_MIDDLE &&
		   inside(g.steps) {begin_graph(s, g, desk.x, desk.y, true)}
	case .MOUSE_WHEEL:
		desk.x, desk.y = x, y
		step := int(e.wheel.y * 3)
		if inside(g.library) {s.library_scroll = max(0, s.library_scroll - step); return true}
		if inside(g.preview) {s.code_scroll = max(0, s.code_scroll - step)} else {
			if inside(g.steps) {s.graph.pan.y = clamp(s.graph.pan.y + step * 16, -20000, 20000)}
		}
	}
	return true
}
