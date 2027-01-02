// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/input"
import "core:fmt"
import "core:strings"
import sdl "vendor:sdl3"

Chord :: struct {
	key:         sdl.Scancode,
	ctrl, shift: bool,
}
Key_Set :: [len(commands)]Chord
bindings: Key_Set
factory_keys: Key_Set
binding_names: [len(commands)][32]u8

// Physical keys match the editor's existing controls across keyboard layouts.
// Navigation, text editing, system modifiers and layout slots stay separate.
key_names := "ABCDEFGHIJKLMNOPQRSTUVWXYZ1234567890"
function_names := [?]string {
	"F1",
	"F2",
	"F3",
	"F4",
	"F5",
	"F6",
	"F7",
	"F8",
	"F9",
	"F10",
	"F11",
	"F12",
}

chord_key :: proc(key: sdl.Scancode) -> string {
	if key >= .A && key <= ._0 {
		i := int(key) - int(sdl.Scancode.A)
		return key_names[i:i + 1]
	}
	if key >= .F1 && key <= .F12 {return function_names[int(key) - int(sdl.Scancode.F1)]}
	#partial switch key {
	case .RETURN:
		return "Enter"
	case .SPACE:
		return "Space"
	case .HOME:
		return "Home"
	case .DELETE:
		return "Delete"
	case .COMMA:
		return ","
	case .MINUS:
		return "-"
	case .EQUALS:
		return "+"
	}
	return ""
}

chord_text :: proc(c: Chord) -> string {
	if c == {} {return ""}
	return fmt.tprintf(
		"%s%s%s",
		"Ctrl " if c.ctrl else "",
		"Shift " if c.shift else "",
		chord_key(c.key),
	)
}

parse_chord :: proc(label: string) -> (Chord, bool) {
	if label == "" {return {}, true}
	ctrl := strings.has_prefix(label, "Ctrl ")
	name := strings.trim_prefix(label, "Ctrl ")
	shift := strings.has_prefix(name, "Shift ")
	name = strings.trim_prefix(name, "Shift ")
	if name == "" {return {}, false}
	for i in int(sdl.Scancode.A) ..= int(sdl.Scancode.DELETE) {
		if chord_key(sdl.Scancode(i)) == name {return {sdl.Scancode(i), ctrl, shift}, true}
	}
	return {}, false
}

event_chord :: proc(k: sdl.KeyboardEvent) -> Chord {
	if k.mod & (sdl.KMOD_ALT | sdl.KMOD_GUI) != {} || chord_key(k.scancode) == "" {return {}}
	return {k.scancode, k.mod & sdl.KMOD_CTRL != {}, k.mod & sdl.KMOD_SHIFT != {}}
}

fixed_key :: proc(cmd: Command) -> bool {
	#partial switch cmd {
	case .Console_View,
	     .Assets,
	     .Classes,
	     .Capture,
	     .Captures,
	     .Theme,
	     .Scale_Up,
	     .Scale_Down,
	     .Scale_Reset:
		return true
	}
	return false
}

binding_owner :: proc(set: Key_Set, c: Chord) -> int {
	if c == {} {return -1}
	for b, i in set {if b == c {return i}}
	// The shell handles global keys before the mission editor and ignores Shift.
	for b, i in set {
		if fixed_key(commands[i].cmd) &&
		   b.key == c.key &&
		   (b.ctrl == c.ctrl || b.key == .F12) {return i}
	}
	return -1
}

bound_command :: proc(k: sdl.KeyboardEvent) -> Command {
	c := event_chord(k)
	if c == {} {return .None}
	for b, i in bindings {if b == c {return commands[i].cmd}}
	return .None
}

shortcut :: proc(cmd: Command) -> string {
	for item in commands {if item.cmd == cmd {return item.shortcut}}
	return ""
}

apply_bindings :: proc(set: Key_Set) {
	bindings = set
	for &item, i in commands {
		n := copy(binding_names[i][:], chord_text(set[i]))
		item.shortcut = string(binding_names[i][:n])
	}
}

binding_path :: proc() -> string {
	p := pref_file()
	return fmt.tprintf("%s-keys-v1", p) if p != "" else ""
}

binding_data :: proc(set, defaults: Key_Set) -> string {
	out := strings.builder_make()
	strings.write_string(&out, "A3WB-KEYS-1\n")
	for c, i in set {
		if c != defaults[i] {fmt.sbprintf(&out, "%v=%s\n", commands[i].cmd, chord_text(c))}
	}
	return strings.to_string(out)
}

// Validate the final set so swaps work regardless of file order.
decode_bindings :: proc(data: string, defaults: Key_Set) -> (Key_Set, bool) {
	if !strings.has_prefix(data, "A3WB-KEYS-1\n") ||
	   !strings.has_suffix(data, "\n") ||
	   len(data) > 8192 {return defaults, false}
	lines := strings.split_n(data, "\n", len(commands) + 3)
	defer delete(lines)
	if len(lines) > len(commands) + 2 {return defaults, false}
	set := defaults
	seen: [len(commands)]bool
	for line in lines[1:len(lines) - 1] {
		sep := strings.index(line, "=")
		if sep <= 0 {return defaults, false}
		name, label := line[:sep], line[sep + 1:]
		ok: bool
		idx := -1
		for item, i in commands {
			if !fixed_key(item.cmd) && fmt.tprintf("%v", item.cmd) == name {idx = i; break}
		}
		if idx < 0 || seen[idx] {return defaults, false}
		seen[idx] = true
		set[idx], ok = parse_chord(label)
		if !ok {return defaults, false}
	}
	for c, i in set {
		if fixed_key(commands[i].cmd) || c == {} {continue}
		set[i] = {}
		if binding_owner(set, c) >= 0 {return defaults, false}
		set[i] = c
	}
	return set, true
}

init_bindings :: proc(restore: bool) {
	for item, i in commands {
		c, ok := parse_chord(item.shortcut)
		assert(ok)
		factory_keys[i] = c
	}
	bindings = factory_keys
	if !restore {return}
	data, ok := input.read(binding_path(), 8192)
	defer delete(data)
	if !ok {return}
	set, valid := decode_bindings(string(data), factory_keys)
	if valid {apply_bindings(set)} else {fmt.eprintln("Invalid shortcuts. Using defaults.")}
}

store_bindings :: proc(next: Key_Set) -> bool {
	if next == bindings {return true}
	text := binding_data(next, factory_keys)
	defer delete(text)
	if !save_changed(binding_path(), transmute([]u8)text) {return false}
	apply_bindings(next)
	return true
}
