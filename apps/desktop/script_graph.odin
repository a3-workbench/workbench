// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/sqf"
import "core:fmt"
import sdl "vendor:sdl3"

Script_Graph :: struct {
	offsets:           [128][2]int,
	pan, start, entry: [2]int,
	drag:              enum {
		None,
		Pan,
		Move,
		Wire,
		Entry,
		First,
	},
}

node_icons := [sqf.Kind]Icon {
	.Wait          = .Rotate,
	.Repeat        = .Rotate,
	.Else          = .Layout,
	.End           = .Check,
	.Wait_Player   = .Player,
	.Wait_Flag     = .Flag,
	.Flag_On       = .Flag,
	.Flag_Off      = .Flag,
	.If_Server     = .Globe,
	.If_Client     = .Eye,
	.If_MP         = .Layers,
	.If_Alive      = .Player,
	.If_Vehicle    = .Camera,
	.If_Day        = .Sun,
	.If_Rain       = .Image,
	.If_Flag       = .Flag,
	.If_Players    = .Character,
	.If_Time       = .Sun,
	.Hint          = .Flag,
	.Hint_Silent   = .Eye,
	.Chat          = .Character,
	.Log           = .File,
	.Group         = .Player,
	.Side          = .Character,
	.Title         = .Video,
	.Subtitle      = .Video,
	.Clear         = .Cross,
	.Fade_Out      = .Video,
	.Fade_In       = .Eye,
	.Map_On        = .Map,
	.Map_Off       = .Map,
	.HUD_On        = .Eye,
	.HUD_Off       = .Eye,
	.Marker_On     = .Pin,
	.Marker_Off    = .Pin,
	.Marker_Center = .Target,
	.Play_Sound    = .Video,
	.Play_Music    = .Video,
	.Stop_Music    = .Cross,
	.Music_Vol     = .Settings,
	.Radio_Vol     = .Settings,
	.Audio_Vol     = .Settings,
	.Hour          = .Sun,
	.Timescale     = .Rotate,
	.Overcast      = .Globe,
	.Rain          = .Layers,
	.Fog           = .Image,
	.Waves         = .Layers,
	.Lightning     = .Sun,
	.Rainbow       = .Image,
	.Weather       = .Check,
	.Heal          = .Plus,
	.Stamina_On    = .Character,
	.Stamina_Off   = .Character,
	.Respawn       = .Rotate,
	.Face          = .Rotate,
	.Teleport      = .Pin,
	.Marker_Local  = .Player,
}

node_rect :: proc(s: ^Script_View, g: Script_Layout, i: int) -> Region {
	b := g.steps
	w := clamp(b.w - 48, 120, 226)
	gap := clamp((b.w - w - 64) / 2, 0, 116)
	spacing := clamp((b.h - 212) / 2, 110, 141)
	count := clamp(len(s.blocks), 1, 5)
	if count > 3 {spacing = clamp((b.h - 193) / (count - 1), 107, 141)}
	top := max(82, (b.h - (count - 1) * spacing - 80) / 2 + 22)
	dx := (i % 3 - 1) * gap
	if s.flow.issue == "" &&
	   i < len(s.blocks) &&
	   (sqf.starts_scope(s.blocks[i].kind) ||
			   s.blocks[i].kind == .Else ||
			   s.blocks[i].kind == .End ||
			   s.flow.depth[i] > 0) {
		dx = (min(s.flow.depth[i], 3) - 1) * gap / 2
	}
	offset := s.graph.pan + s.graph.offsets[i]
	return {b.x + (b.w - w) / 2 + dx + offset.x, b.y + top + i * spacing + offset.y, w, 76}
}

entry_node :: proc(s: ^Script_View, g: Script_Layout) -> Region {
	b := node_rect(s, g, 0)
	p := s.graph.entry - s.graph.offsets[0]
	return {b.x + min(95, g.steps.w / 5) + p.x, b.y - 70 + p.y, 120, 32}
}

reveal_node :: proc(s: ^Script_View, g: Script_Layout) {
	if len(s.blocks) == 0 {return}
	b := node_rect(s, g, s.row)
	a := g.steps
	s.graph.pan.x += clamp(b.x, a.x + 16, max(a.x + 16, a.x + a.w - b.w - 16)) - b.x
	s.graph.pan.y += clamp(b.y, a.y + 14, max(a.y + 14, a.y + a.h - b.h - 14)) - b.y
}

node_hit :: proc(s: ^Script_View, g: Script_Layout, x, y: int) -> int {
	b := g.steps
	if x < b.x || x >= b.x + b.w || y < b.y || y >= b.y + b.h {return -1}
	for step in 0 ..< len(s.blocks) {
		index := len(s.blocks) - 1 - step
		if step == 0 {index = s.row} else if index >= s.row {index += 1}
		box := node_rect(s, g, index)
		if x >= box.x &&
		   x < box.x + box.w &&
		   y >= box.y - 7 &&
		   y < box.y + box.h + 8 {return index}
	}
	return -1
}

begin_graph :: proc(s: ^Script_View, g: Script_Layout, x, y: int, pan: bool) {
	i := node_hit(s, g, x, y)
	entry := entry_node(s, g)
	if !pan && x >= entry.x && x < entry.x + entry.w && y >= entry.y && y < entry.y + entry.h + 7 {
		s.graph.drag = .Entry
		s.graph.start = [2]int{x, y} - s.graph.entry
		if abs(x - entry.x - entry.w + 27) <= 12 &&
		   abs(y - entry.y - entry.h) <= 12 {s.graph.drag = .First}
		return
	}
	if i < 0 || pan {
		s.graph.drag = .Pan
		s.graph.start = [2]int{x, y} - s.graph.pan
		return
	}
	script_select(s, i)
	b := node_rect(s, g, i)
	if abs(x - b.x - b.w + 27) <= 12 && abs(y - b.y - b.h) <= 12 {
		s.graph.drag = .Wire
		return
	}
	s.graph.drag = .Move
	s.graph.start = [2]int{x, y} - s.graph.offsets[i]
}

drag_graph :: proc(s: ^Script_View, g: Script_Layout, x, y: int) {
	d := [2]int{x, y} - s.graph.start
	for &v in d {v = clamp(v, -20000, 20000)}
	if s.graph.drag == .Pan {s.graph.pan = d}
	if s.graph.drag == .Entry && s.graph.entry != d {s.graph.entry = d; s.dirty = true}
	if s.graph.drag == .Move &&
	   len(s.blocks) > 0 &&
	   s.graph.offsets[s.row] != d {s.graph.offsets[s.row] = d; s.dirty = true}
}

// Generated SQF is a single execution chain. Reconnect by inserting the
// destination immediately after the source, never creating a cycle.
connect_node :: proc(s: ^Script_View, g: Script_Layout, x, y: int) {
	i := node_hit(s, g, x, y)
	if i < 0 {return}
	at := 0
	if s.graph.drag != .First {
		if i == s.row {return}
		at = s.row + 1 if i > s.row else s.row
	}
	block, offset := s.blocks[i], s.graph.offsets[i]
	for i != at {
		j := i + 1 if i < at else i - 1
		s.blocks[i], s.graph.offsets[i] = s.blocks[j], s.graph.offsets[j]
		i = j
	}
	s.blocks[at], s.graph.offsets[at] = block, offset
	script_select(s, at)
	script_refresh(s)
	reveal_node(s, g)
}

node_port :: proc(r: ^sdl.Renderer, x, y, color: int) {
	dialog_rect(r, x - 6, y - 5, 12, 10, Edge)
	dialog_rect(r, x - 5, y - 6, 10, 12, Edge)
	dialog_rect(r, x - 4, y - 3, 8, 6, color)
	dialog_rect(r, x - 3, y - 4, 6, 8, color)
}

node_wire :: proc(r: ^sdl.Renderer, from: Region, x, y, color: int) {
	sx, sy := f32(from.x + from.w - 27), f32(from.y + from.h)
	ex, ey := f32(x), f32(y)
	offset := clamp(abs(ey - sy) * 0.65, 25, 90)
	prev := [2]f32{sx, sy}
	rgb := theme_color(color)
	sdl.SetRenderDrawBlendMode(r, sdl.BLENDMODE_BLEND)
	defer sdl.SetRenderDrawBlendMode(r, sdl.BLENDMODE_NONE)
	for i in 1 ..= 30 {
		t := f32(i) / 30
		u := 1 - t
		k := t * t * (3 - 2 * t)
		p := [2]f32{sx + (ex - sx) * k, sy + (ey - sy) * k + 3 * u * t * (u - t) * offset}
		wire_segment(r, prev, p, rgb)
		prev = p
	}
}

draw_step_node :: proc(r: ^sdl.Renderer, s: ^Script_View, g: Script_Layout, i: int) {
	b := node_rect(s, g, i)
	a := g.steps
	if b.y + b.h + 8 < a.y || b.y > a.y + a.h + 8 || b.x + b.w < a.x || b.x > a.x + a.w {return}
	item := s.blocks[i]
	highlight := i == s.row || inside(b)
	color := Accent if sqf.valid(item) else Gold
	dialog_rect(r, b.x + 3, b.y + 4, b.w, b.h, Edge)
	dialog_rect(r, b.x, b.y, b.w, b.h, Pane)
	dialog_rect(r, b.x, b.y, b.w, 35, Chosen if highlight else Raised)
	dialog_rect(r, b.x, b.y, b.w, b.h, color if highlight else Border, true)
	icon(r, b.x + 12, b.y + 10, node_icons[item.kind], color)
	ui_text(r, b.x + 38, b.y + 8, sqf.library[item.kind].label, Ink, true, b.w - 77)
	ui_text(r, b.x + b.w - 36, b.y + 8, fmt.tprintf("%02d", i + 1), Soft)
	label := item.value
	if sqf.library[item.kind].arg == .None {
		label = sqf.library[item.kind].before
		if item.kind == .End &&
		   s.flow.issue == "" {label = fmt.tprintf("End of %02d", s.flow.partner[i] + 1)}
		if item.kind == .Else &&
		   s.flow.issue == "" {label = fmt.tprintf("False case of %02d", s.flow.partner[i] + 1)}
	}
	if item.kind == .Wait ||
	   item.kind == .Fade_In ||
	   item.kind == .Fade_Out {label = fmt.tprintf("%s s", label)}
	ui_text(r, b.x + 13, b.y + 46, label, Ink, false, b.w - 24)
	node_port(r, b.x + 27, b.y, color)
	node_port(r, b.x + b.w - 27, b.y + b.h, color)
}

draw_graph :: proc(r: ^sdl.Renderer, s: ^Script_View, g: Script_Layout) {
	a := g.steps
	sdl.SetRenderClipRect(r, &sdl.Rect{i32(a.x), i32(a.y), i32(a.w), i32(a.h)})
	defer sdl.SetRenderClipRect(r, nil)
	dialog_rect(r, a.x, a.y, a.w, a.h, Edge)
	dialog_color(r, Border)
	for y := a.y + (s.graph.pan.y %% 20); y < a.y + a.h; y += 20 {
		for x := a.x + (s.graph.pan.x %% 20); x < a.x + a.w; x += 20 {
			sdl.RenderPoint(r, f32(x), f32(y))
			sdl.RenderPoint(r, f32(x + 1), f32(y))
		}
	}
	entry := entry_node(s, g)
	branch_wires(r, s, g)
	prev := entry
	for _, i in s.blocks {
		b := node_rect(s, g, i)
		if !(s.flow.issue == "" && s.blocks[i].kind == .Else) &&
		   min(b.y, prev.y) < a.y + a.h &&
		   max(prev.y, b.y) + prev.h >= a.y {
			node_wire(r, prev, b.x + 27, b.y, Accent if i == s.row else Soft)
		}
		prev = b
	}
	if s.graph.drag == .First {node_wire(r, entry, desk.x, desk.y, Gold)}
	if s.graph.drag == .Wire {node_wire(r, node_rect(s, g, s.row), desk.x, desk.y, Gold)}
	dialog_rect(r, entry.x, entry.y, entry.w, entry.h, Chosen)
	icon(r, entry.x + 10, entry.y + 8, .Pointer, Accent)
	ui_text(r, entry.x + 36, entry.y + 7, "Start", Ink, true)
	node_port(r, entry.x + entry.w - 27, entry.y + entry.h, Accent)
	if len(s.blocks) == 0 {ui_text(r, a.x + 16, a.y + 20, "Add a node to begin", Soft); return}
	for _, i in s.blocks {if i != s.row {draw_step_node(r, s, g, i)}}
	draw_step_node(r, s, g, s.row)
}


// Distribute coverage across the minor axis, keeping a solid one-pixel
// core and soft edges even with the software renderer.
wire_segment :: proc(r: ^sdl.Renderer, start, finish: [2]f32, rgb: int) {
	a, b := start, finish
	swap := abs(b.y - a.y) > abs(b.x - a.x)
	if swap {a = {a.y, a.x}; b = {b.y, b.x}}
	if a.x > b.x {a, b = b, a}
	if int(a.x) == int(b.x) {return}
	if b.x - a.x > 96 {
		sdl.SetRenderDrawColor(r, u8(rgb >> 16), u8(rgb >> 8), u8(rgb), 255)
		sdl.RenderLine(r, start.x, start.y, finish.x, finish.y)
		return
	}
	for x in int(a.x) ..< int(b.x) {
		t := clamp((f32(x) + 0.5 - a.x) / (b.x - a.x), 0, 1)
		y := a.y + (b.y - a.y) * t
		for j in int(y) - 1 ..= int(y) + 1 {
			opacity := clamp(1.42 - abs(y - f32(j) - 0.5), 0, 1)
			if opacity <= 0 {continue}
			sdl.SetRenderDrawColor(r, u8(rgb >> 16), u8(rgb >> 8), u8(rgb), u8(255 * opacity))
			if swap {sdl.RenderPoint(r, f32(j), f32(x))} else {sdl.RenderPoint(r, f32(x), f32(j))}
		}
	}
}
