// SPDX-License-Identifier: MPL-2.0
package main

import "core:fmt"
import "core:os"
import sdl "vendor:sdl3"
import "../../core/workspace"

main :: proc() {
	if !run() {
		fmt.eprintln("SDL:", sdl.GetError())
		os.exit(1)
	}
}

run :: proc() -> bool {
	if !sdl.Init({.VIDEO}) {return false}
	defer sdl.Quit()

	window := sdl.CreateWindow("A3 Workbench", 800, 500, {.RESIZABLE, .HIGH_PIXEL_DENSITY})
	if window == nil {return false}
	defer sdl.DestroyWindow(window)
	renderer := sdl.CreateRenderer(window, nil)
	if renderer == nil {return false}
	defer sdl.DestroyRenderer(renderer)

	smoke := len(os.args) == 2 && os.args[1] == "--smoke-test"
	message: cstring = "Open a mission or addon by passing its folder on the command line."
	if len(os.args) == 2 && !smoke {
		switch workspace.detect(os.args[1]) {
		case .Mission: message = "Eden mission"
		case .Addon:   message = "Arma 3 addon"
		case .HEMTT:   message = "HEMTT project"
		case .Unknown: message = "No mission or addon found."
		}
	}

	// Temporary startup surface for testing SDL before the editor toolkit lands.
	for {
		if !sdl.SetRenderDrawColor(renderer, 29, 32, 36, 255) || !sdl.RenderClear(renderer) ||
		   !sdl.SetRenderDrawColor(renderer, 225, 228, 233, 255) ||
		   !sdl.RenderDebugText(renderer, 24, 24, message) || !sdl.RenderPresent(renderer) {
			return false
		}
		if smoke {return true}
		event: sdl.Event
		if !sdl.WaitEvent(&event) {return false}
		if event.type == .QUIT || event.type == .WINDOW_CLOSE_REQUESTED {return true}
	}
}
