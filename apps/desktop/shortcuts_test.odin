// SPDX-License-Identifier: MPL-2.0
package main

import "core:testing"
import sdl "vendor:sdl3"

@(test)
shortcut_file :: proc(t: ^testing.T) {
	defaults: Key_Set
	for item, i in commands {
		c, ok := parse_chord(item.shortcut)
		testing.expect(t, ok && chord_text(c) == item.shortcut)
		defaults[i] = c
	}
	for c, i in defaults {
		if c != {} &&
		   !fixed_key(commands[i].cmd) {testing.expect(t, binding_owner(defaults, c) == i)}
	}
	overrides := "A3WB-KEYS-1\nSave=Ctrl Z\nUndo=Ctrl S\nHelp=\nVisual_Script=Ctrl Shift F9\n"
	set, valid := decode_bindings(overrides, defaults)
	testing.expect(t, valid && set != defaults)
	text := binding_data(set, defaults)
	defer delete(text)
	restored, ok := decode_bindings(text, defaults)
	testing.expect(t, ok && restored == set)
	invalid_files := []string {
		"A3WB-KEYS-1\nSave=Ctrl Z\n",
		"A3WB-KEYS-1\nSave=Shift F12\n",
		"A3WB-KEYS-1\nSave=Ctrl Shift B\n",
		"A3WB-KEYS-1\nSave=Ctrl B\n",
		"A3WB-KEYS-1\nSave=Ctrl Shift S\nSave=Q\n",
		"A3WB-KEYS-1\nCapture=\n",
		"A3WB-KEYS-1\nSave=Alt 1\n",
		"A3WB-KEYS-1\nUnknown=F11\n",
		"A3WB-KEYS-1\nSave=Ctrl",
		"A3WB-KEYS-2\n",
	}
	for invalid in invalid_files {
		result, accepted := decode_bindings(invalid, defaults)
		testing.expect(t, !accepted && result == defaults)
	}
}

@(test)
shortcut_modifiers :: proc(t: ^testing.T) {
	testing.expect(t, event_chord({scancode = .P, mod = sdl.KMOD_SHIFT}) == Chord{.P, false, true})
	testing.expect(t, event_chord({scancode = .P, mod = sdl.KMOD_CTRL | sdl.KMOD_ALT}) == {})
	testing.expect(t, event_chord({scancode = .P, mod = sdl.KMOD_GUI}) == {})
	testing.expect(t, event_chord({scancode = .TAB}) == {})
	testing.expect(t, event_chord({scancode = .ESCAPE}) == {})
}
