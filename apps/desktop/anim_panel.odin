// SPDX-License-Identifier: MPL-2.0
package main

import "core:fmt"
import "core:strings"
import sdl "vendor:sdl3"

Anim_Action :: enum {
	Close,
	Play,
	Stop,
	Loop,
	Earlier,
	Later,
	Delete,
	Mode,
	Less,
	More,
	Copy,
	Export,
}
Anim_Layout :: struct {
	box, stage, target, move, track: Region,
	keys:                            [Anim_Action]Region,
	presets:                         [Anim_Kind]Region,
}

anim_layout :: proc(w, h: int) -> Anim_Layout {
	g: Anim_Layout
	width, height := clamp(w - 40, 602, 1040), clamp(h - 40, 510, 666)
	x, y := (w - width) / 2, (h - height) / 2
	side := clamp(width / 3, 240, 335)
	right := x + width - side
	g.box = {x, y, width, height}
	g.stage = {x + 158, y + 48, width - side - 178, height - 264}
	g.target = {right, y + 77, side - 16, 31}
	g.move = {right, y + 145, side - 16, 31}
	g.track = {x + 17, y + height - 139, width - 34, 58}
	for &b, i in g.presets {b = {x + 14, y + 82 + int(i) * min(40, (height - 300) / 7), 132, min(37, (height - 300) / 7 - 2)}}
	t := y + height - 199
	g.keys = {
		.Close   = {x + width - 46, y + 8, 32, 31},
		.Play    = {x + 17, t, 74, 31},
		.Stop    = {x + 94, t, 68, 31},
		.Loop    = {x + 165, t, 80, 31},
		.Earlier = {right, y + 252, 71, 32},
		.Later   = {right + 75, y + 252, 66, 32},
		.Delete  = {right + 146, y + 252, side - 162, 32},
		.Mode    = {right, y + 199, side - 158, 32},
		.Less    = {x + width - 142, y + 199, 28, 32},
		.More    = {x + width - 44, y + 199, 28, 32},
		.Copy    = {x + width - 228, y + height - 55, 97, 33},
		.Export  = {x + width - 126, y + height - 55, 110, 33},
	}
	return g
}

anim_timeline :: proc(r: ^sdl.Renderer, a: ^Anim_Editor, b: Region) {
	total := anim_total(a)
	dialog_rect(r, b.x, b.y, b.w, b.h, Edge)
	if total == 0 {ui_text(r, b.x + 12, b.y + 20, "Choose a pose to begin", Soft); return}
	at := 0
	for c, i in a.cues {
		x := b.x + b.w * at / total
		at += c.duration
		width := b.x + b.w * at / total - x
		dialog_rect(r, x, b.y, max(1, width - 2), b.h, Chosen if i == a.selected else Raised)
		dialog_rect(r, x, b.y, max(1, width - 2), 2, Accent if i == a.selected else Border)
		if width > 56 {
			ui_text(r, x + 10, b.y + 9, anim_labels[c.kind], Ink, true, width - 20)
			ui_text(
				r,
				x + 10,
				b.y + 31,
				fmt.tprintf("%.1f s", f32(c.duration) / 1000),
				Soft,
				false,
				width - 20,
			)
		}
	}
	for i in 0 ..= 8 {
		x := b.x + b.w * i / 8
		dialog_rect(r, x, b.y - 7, 1, 7, Soft)
		if i < 8 {ui_text(r, x + 3, b.y - 22, fmt.tprintf("%.2f", f32(total * i) / 8000), Dim)}
	}
	playhead := b.x + b.w * a.elapsed / total
	dialog_rect(r, playhead - 1, b.y - 8, 2, b.h + 13, Gold)
	dialog_rect(r, playhead - 4, b.y - 8, 8, 6, Gold)
}

draw_anim :: proc(r: ^sdl.Renderer) {
	a := &anim_editor
	if !a.active {return}
	anim_tick(a, sdl.GetTicks())
	g := anim_layout(desk.w, desk.h)
	b := g.box
	sdl.SetRenderDrawBlendMode(r, sdl.BLENDMODE_BLEND)
	sdl.SetRenderDrawColor(r, 0, 4, 9, 117)
	sdl.RenderFillRect(r, nil)
	sdl.SetRenderDrawBlendMode(r, sdl.BLENDMODE_NONE)
	dialog_rect(r, b.x, b.y, b.w, b.h, Pane)
	dialog_rect(r, b.x, b.y, b.w, b.h, Border, true)
	icon(r, b.x + 16, b.y + 16, .Character, Accent)
	ui_text(r, b.x + 44, b.y + 15, "Animation sequencer", Ink, true)
	ui_text(r, b.x + 16, b.y + 56, "Add clip", Soft, true)
	for box, k in g.presets {script_button(r, box, anim_labels[k])}
	ui_text(r, g.target.x, b.y + 52, "Unit variable", Soft)
	script_field(r, g.target, &a.target.editor, a.field == .Target)
	ui_text(r, g.move.x, b.y + 120, "Animation class", Soft)
	mode := "playMove"
	if len(a.cues) > 0 {
		c := a.cues[a.selected]
		if c.instant {mode = "switchMove"}
		if c.kind == .Wait {mode = "sleep"}
		if c.kind != .Wait &&
		   c.kind != .Reset {script_field(r, g.move, &a.move.editor, a.field == .Move)}
		ui_text(r, b.x + b.w - 107, b.y + 205, fmt.tprintf("%.1f s", f32(c.duration) / 1000), Ink)
	}
	actions := [Anim_Action]string {
		.Close   = "",
		.Play    = "Pause" if a.playing else "Play",
		.Stop    = "Stop",
		.Loop    = "Loop",
		.Earlier = "Earlier",
		.Later   = "Later",
		.Delete  = "Remove",
		.Mode    = mode,
		.Less    = "-",
		.More    = "+",
		.Copy    = "Copy SQF",
		.Export  = "Export SQF",
	}
	for box, k in g.keys {
		script_button(r, box, actions[k], k == .Export || k == .Play || (k == .Loop && a.loop))
	}
	icon(r, g.keys[.Close].x + 8, b.y + 15, .Cross, Ink)
	ui_text(
		r,
		b.x + 259,
		g.keys[.Play].y + 6,
		fmt.tprintf("%.2f / %.2f s", f32(a.elapsed) / 1000, f32(anim_total(a)) / 1000),
		Ink,
	)
	anim_timeline(r, a, g.track)
	anim_stage(r, a, g.stage)
	label :=
		a.status if a.status != "" else "Space plays timing. Drag to scrub. Export creates a new mission script."
	ui_text(r, b.x + 17, b.y + b.h - 47, label, Soft, false, b.w - 258)
}

anim_action :: proc(v: ^Preview, a: ^Anim_Editor, key: Anim_Action) {
	a.status = ""
	switch key {
	case .Close:
		hide_anim()
	case .Play:
		if a.elapsed >= anim_total(a) {a.elapsed = 0}
		a.playing = !a.playing && len(a.cues) > 0
		a.last = sdl.GetTicks()
	case .Stop:
		a.playing = false; anim_select(a, 0)
	case .Loop:
		a.loop = !a.loop
	case .Earlier:
		anim_order(a, -1)
	case .Later:
		anim_order(a, 1)
	case .Delete:
		anim_order(a, 0)
	case .Mode:
		if len(a.cues) == 0 {return}
		c := &a.cues[a.selected]
		if c.kind != .Reset && c.kind != .Wait {c.instant = !c.instant}
	case .Less, .More:
		if len(a.cues) == 0 {return}
		c := &a.cues[a.selected]
		c.duration = clamp(c.duration + (100 if key == .More else -100), 100, 60000)
		anim_select(a, a.selected)
	case .Copy, .Export:
		source, ok := anim_sqf(a)
		if !ok {a.status = "Check the unit and animation class names."; return}
		defer delete(source)
		if key == .Copy {
			a.status =
				"Copied SQF." if sdl.SetClipboardText(strings.clone_to_cstring(source, context.temp_allocator)) else "Clipboard unavailable."
		} else {
			a.status =
				"Created a new animation script." if anim_export(v.path, source) else "Open a writable mission before exporting."
		}
	}
}

anim_scrub :: proc(a: ^Anim_Editor, b: Region, x: int) {
	time := clamp(x - b.x, 0, b.w) * anim_total(a) / b.w
	i, _ := anim_at(a, time)
	if i >= 0 {anim_select(a, i)}
	a.elapsed = time
}

anim_event :: proc(v: ^Preview, r: ^sdl.Renderer, e: ^sdl.Event) -> bool {
	a := &anim_editor
	if !a.active {return false}
	g := anim_layout(desk.w, desk.h)
	#partial switch e.type {
	case .MOUSE_MOTION, .MOUSE_BUTTON_DOWN:
		if !sdl.ConvertEventToRenderCoordinates(r, e) {return true}
		if e.type == .MOUSE_MOTION {
			desk.x, desk.y = int(e.motion.x), int(e.motion.y)
			if a.dragging {anim_scrub(a, g.track, desk.x)}
			return true
		}
		if e.button.button != sdl.BUTTON_LEFT {return true}
		desk.x, desk.y = int(e.button.x), int(e.button.y)
		anim_focus(a, .None)
		for box, k in g.keys {if inside(box) {anim_action(v, a, k); return true}}
		for box, k in g.presets {if inside(box) {anim_add(a, k); return true}}
		if inside(g.track) {a.dragging = true; anim_scrub(a, g.track, desk.x)}
		if inside(
			g.target,
		) {anim_focus(a, .Target); a.target.editor.mark = 0; a.target.editor.caret = len(a.target.editor.data)}
		if inside(g.move) &&
		   len(a.cues) > 0 &&
		   a.cues[a.selected].kind != .Reset &&
		   a.cues[a.selected].kind != .Wait {
			anim_focus(a, .Move)
			a.move.editor.mark = 0
			a.move.editor.caret = len(a.move.editor.data)
		}
	case .MOUSE_BUTTON_UP, .WINDOW_FOCUS_LOST:
		a.dragging = false
	case .TEXT_INPUT, .KEY_DOWN:
		anim_key(v, a, e)
	case .MOUSE_WHEEL, .KEY_UP:
	case:
		return false
	}
	return true
}

anim_key :: proc(v: ^Preview, a: ^Anim_Editor, e: ^sdl.Event) {
	if a.field == .None {
		if e.type != .KEY_DOWN {return}
		#partial switch e.key.scancode {
		case .SPACE:
			if !e.key.repeat {anim_action(v, a, .Play)}
		case .ESCAPE:
			hide_anim()
		case .DELETE:
			anim_order(a, 0)
		case .LEFT, .RIGHT:
			d := 1 if e.key.scancode == .RIGHT else -1
			if e.key.mod & sdl.KMOD_CTRL !=
			   {} {anim_order(a, d)} else {anim_select(a, a.selected + d)}
		}
		return
	}
	p := &a.target if a.field == .Target else &a.move
	if e.type == .TEXT_INPUT {attribute_edit(p, string(e.text.text))} else {
		if e.key.mod & sdl.KMOD_CTRL != {} && e.key.scancode == .F {return}
		#partial switch e.key.scancode {
		case .ESCAPE, .RETURN, .TAB, .KP_ENTER:
			anim_focus(a, .None); return
		case .UP, .DOWN, .PAGEUP, .PAGEDOWN:
			return
		}
		attribute_key(v, p, e.key, 1)
	}
	if a.field == .Move && len(a.cues) > 0 {
		c := &a.cues[a.selected]
		next := string(a.move.editor.data[:])
		if next == c.move {return}
		delete(c.move)
		c.move = strings.clone(next)
		c.kind = .Custom
	}
}
