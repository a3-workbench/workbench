// SPDX-License-Identifier: MPL-2.0
package main

import "core:fmt"
import sdl "vendor:sdl3"

// The editor has one active text field. A Wayland compositor without
// text-input-v3 may still provide a layout through keyboard events.
fallback_window: ^sdl.Window

begin_typing :: proc(window: ^sdl.Window) {
	fallback_window = nil
	if window != nil && !sdl.StartTextInput(window) {fallback_window = window}
}

end_typing :: proc(window: ^sdl.Window) {
	fallback_window = nil
	if window != nil {_ = sdl.StopTextInput(window)}
}

fallback_text :: proc(event: ^sdl.Event) {
	if fallback_window == nil || event.type != .KEY_DOWN {return}
	key := event.key
	if key.mod & (sdl.KMOD_CTRL | sdl.KMOD_GUI | sdl.KMOD_ALT) != {} {return}
	value := rune(sdl.GetKeyFromScancode(key.scancode, key.mod, false))
	if value < 32 || value > 0x10ffff || (value >= 127 && value <= 159) {return}
	next: sdl.Event
	next.type = .TEXT_INPUT
	next.text.text = fmt.ctprintf("%c", value)
	event^ = next
}
