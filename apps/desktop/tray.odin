// SPDX-License-Identifier: MPL-2.0
package main

import sdl "vendor:sdl3"

tray_show :: proc "c" (data: rawptr, _: ^sdl.TrayEntry) {
	w := cast(^sdl.Window)data
	sdl.ShowWindow(w)
	sdl.RestoreWindow(w)
	sdl.RaiseWindow(w)
}

tray_exit :: proc "c" (_: rawptr, _: ^sdl.TrayEntry) {
	e: sdl.Event
	e.type = .QUIT
	_ = sdl.PushEvent(&e)
}

create_tray :: proc(w: ^sdl.Window) -> ^sdl.Tray {
	surface := sdl.CreateSurfaceFrom(48, 48, .RGBA32, raw_data(logo_large), 192)
	if surface == nil {return nil}
	defer sdl.DestroySurface(surface)
	tray := sdl.CreateTray(surface, "A3 Workbench")
	if tray == nil {return nil}
	menu := sdl.CreateTrayMenu(tray)
	if menu == nil {sdl.DestroyTray(tray); return nil}
	show := sdl.InsertTrayEntryAt(menu, -1, "Show Workbench", {.BUTTON})
	exit := sdl.InsertTrayEntryAt(menu, -1, "Quit", {.BUTTON})
	if show == nil || exit == nil {sdl.DestroyTray(tray); return nil}
	sdl.SetTrayEntryCallback(show, tray_show, w)
	sdl.SetTrayEntryCallback(exit, tray_exit, nil)
	return tray
}
