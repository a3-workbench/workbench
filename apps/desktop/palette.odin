// SPDX-License-Identifier: MPL-2.0
package main

import "core:fmt"
import "core:strings"
import sdl "vendor:sdl3"

sections := [?]string{"", "File", "Edit", "View", "Scenario", "Tools", "Help"}

command_icon :: proc(cmd: Command) -> Icon {
	for b in command_icons {if b.cmd == cmd {return b.id}}
	return .Command
}

command_icons := [?]struct {
	cmd: Command,
	id:  Icon,
} {
	{.Rotate_Left, .Rotate},
	{.Rotate_Right, .Rotate},
	{.Join_Group, .Layers},
	{.Split_Group, .Layers},
	{.Select_Group, .Pointer},
	{.Toggle_Sync, .Magnet},
	{.Open, .Folder},
	{.Assets, .Folder},
	{.Launch, .Map},
	{.Play, .Eye},
	{.Play_Mod, .Box},
	{.Sculpt, .Layers},
	{.Snap_Size, .Ruler},
	{.Layouts, .Layout},
	{.Detach_Entities, .PanelLeft},
	{.Detach_Inspector, .PanelRight},
	{.Swap_Panels, .Move},
	{.Dock_All, .Layout},
	{.Attributes, .Settings},
	{.Classes, .Layers},
	{.Face_Editor, .Pointer},
	{.Animation_Editor, .Layout},
	{.Import_Model, .Box},
	{.Console_View, .Command},
	{.Capture, .Camera},
	{.Captures, .Folder},
	{.New_Mission, .File},
	{.Save, .Save},
	{.Review_Disk, .Layers},
	{.Recover_Local, .Copy},
	{.Preferences_View, .Settings},
	{.Undo, .Undo},
	{.Redo, .Redo},
	{.Props, .Box},
	{.Remove_Prop, .Trash},
	{.Search, .Search},
	{.Select, .Pointer},
	{.Move, .Move},
	{.Copy_Entity, .Copy},
	{.Paste_Entity, .File},
	{.Duplicate, .Copy},
	{.Routes, .Pin},
	{.Environment_View, .Sun},
	{.Live_Preview, .Camera},
	{.New_Project, .Folder},
	{.Copy_Position, .Copy},
	{.Snap, .Magnet},
	{.Fit, .Maximize},
	{.Focus, .Focus},
	{.Grid, .Grid},
	{.Heatmap, .Layers},
	{.Satellite, .Globe},
	{.Underwater, .Eye},
	{.Submerged, .Pin},
	{.Grass, .Layers},
	{.Left, .PanelLeft},
	{.Right, .PanelRight},
	{.Map_View, .Map},
	{.Relief, .Camera},
	{.Split, .Layout},
	{.Full, .Maximize},
	{.Theme, .Sun},
	{.Scale_Up, .Plus},
	{.Scale_Down, .Minus},
	{.Scale_Reset, .Rotate},
	{.Help, .Help},
	{.Chapter_Mission, .Map},
	{.Chapter_Intro, .Camera},
	{.Chapter_Win, .Camera},
	{.Chapter_Loss, .Camera},
}

keycap :: proc(r: ^sdl.Renderer, right, y: int, label: string) {
	if label == "" {return}
	w := ui_width(label) + 14
	dialog_rect(r, right - w, y, w, 21, Edge)
	dialog_rect(r, right - w, y, w, 21, Border, true)
	ui_text(r, right - w + 7, y + 1, label, Soft)
}

palette_frame :: proc(r: ^sdl.Renderer, x, y, w, h, found: int) {
	sdl.SetRenderDrawBlendMode(r, sdl.BLENDMODE_BLEND)
	sdl.SetRenderDrawColor(r, 0, 4, 9, 104)
	sdl.RenderFillRect(r, nil)
	sdl.SetRenderDrawBlendMode(r, sdl.BLENDMODE_NONE)
	dialog_rect(r, x, y, w, h, Pane)
	dialog_rect(r, x, y, w, h, Border, true)
	dialog_rect(r, x + 1, y + 1, w - 2, 50, Edge)
	icon(r, x + 19, y + 17, .Search, Accent)
	if desk.query == "" {
		ui_text(r, x + 51, y + 16, "Search commands or shortcuts", Soft)
	}
	ui_text(r, x + 48, y + 16, desk.query, Ink, false, w - 114)
	dialog_rect(r, x + 48 + min(w - 114, ui_width(desk.query)), y + 16, 1, 18, Accent)
	keycap(r, x + w - 15, y + 14, "Esc")
	dialog_rect(r, x, y + 50, w, 1, Border)
	dialog_rect(r, x, y + h - 37, w, 1, Border)
	title := fmt.tprintf("%d commands", found)
	if found == 1 {title = "1 command"}
	ui_text(r, x + 18, y + h - 28, title, Soft)
	keycap(r, x + w - 61, y + h - 29, "Enter")
	ui_text(r, x + w - 49, y + h - 28, "Run", Soft)
}

command_match :: proc(c: Entry, words: []string) -> bool {
	for word in words {
		if !matches(c.title, word) &&
		   !matches(sections[c.section], word) &&
		   !matches(c.shortcut, word) {return false}
	}
	return c.cmd != .Palette
}

command_list :: proc(r: ^sdl.Renderer) {
	palette := desk.typing == .Palette
	x, y, w := menu_left(max(0, desk.menu - 1)), 34, 336
	x = min(x, desk.w - w - 5)
	entries: [len(commands)]Entry
	count := 0
	words := strings.fields(desk.query, context.temp_allocator)
	for c in commands {
		if (palette && command_match(c, words)) || (!palette && c.section == desk.menu) {
			entries[count] = c
			count += 1
		}
	}
	desk.choice = clamp(desk.choice, 0, max(0, count - 1))
	first, rows, step := 0, count, 31
	if palette {
		w = min(584, desk.w - 48)
		x = (desk.w - w) / 2
		y = desk.h / 8
		step = 36
		rows = min(10, count, (desk.h - y - 120) / step)
		first = clamp(desk.choice - rows / 2, 0, count - rows)
		palette_frame(r, x, y, w, 100 + step * max(1, rows), count)
		y += 52
	} else {
		if count > 0 {step = clamp((desk.h - y - 14) / count, 20, step)}
		h := count * step + 10
		dialog_rect(r, x + 3, y + 4, w, h, Edge)
		dialog_rect(r, x, y, w, h, Pane)
		dialog_rect(r, x, y, w, h, Border, true)
	}
	if count == 0 {ui_text(r, x + 18, y + 13, "No matching commands", Soft)}
	for c, i in entries[first:first + rows] {
		b := Region{x + 6, y + 5 + i * step, w - 12, step}
		active := palette && desk.choice == i + first
		hover := inside(b)
		// Keyboard dispatch indexes the entire filtered list, including hidden rows.
		if !palette {register(b, c.cmd)}
		if active || hover {dialog_rect(r, b.x, b.y, b.w, b.h, Chosen if active else Raised)}
		if active {dialog_rect(r, b.x, b.y, 3, b.h, Accent)}
		top := b.y + (step - 18) / 2
		icon(r, x + 18, top + 1, command_icon(c.cmd), Accent if active else Soft)
		if palette {ui_text(r, x + 48, top, sections[c.section], Soft)}
		ui_text(
			r,
			x + (122 if palette else 46),
			top,
			c.title,
			Ink,
			active,
			w - (168 if palette else 94) - ui_width(c.shortcut),
		)
		keycap(r, x + w - 16, top - 2, c.shortcut)
	}
	if palette {
		for c, i in entries[:count] {
			b := Region{}
			if i >= first &&
			   i < first + rows {b = {x + 6, y + 5 + (i - first) * step, w - 12, step}}
			register(b, c.cmd)
		}
	}
}
menu_left :: proc(i: int) -> int {return 162 + i * 53 + (30 if i > 3 else 0)}
