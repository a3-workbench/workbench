// SPDX-License-Identifier: MPL-2.0
package main

import "core:fmt"
import "core:os"
import "core:slice"
import "core:testing"
import sdl "vendor:sdl3"

// Run in isolation on a physical desktop. The full editor presents through
// draw_preview. Measure work separately from the wait for the next frame.
@(test)
visible_profile :: proc(t: ^testing.T) {
	root := os.get_env("A3WB_VISIBLE_ALTIS", context.temp_allocator)
	if root == "" {return}
	if !sdl.Init({.VIDEO}) {testing.expect(t, false, string(sdl.GetError())); return}
	defer sdl.Quit()
	w := sdl.CreateWindow("A3 Workbench", 1920, 1080, {.RESIZABLE, .HIGH_PIXEL_DENSITY})
	if w == nil {testing.expect(t, false, string(sdl.GetError())); return}
	defer sdl.DestroyWindow(w)
	window_icon(w)
	desk = {
		window    = w,
		left      = 246,
		right     = 276,
		grid      = true,
		satellite = true,
	}
	init_bindings(false)
	r := create_renderer(w)
	if r == nil {testing.expect(t, false, string(sdl.GetError())); return}
	defer sdl.DestroyRenderer(r)
	if !ui_load(r) || !load_brand(r) {testing.expect(t, false); return}
	defer ui_destroy()
	load_altis_texture(r, root)
	defer {
		release_scenery(&scenery)
		if desk.background != nil {sdl.DestroyTexture(desk.background)}
		delete(desk.heights)
		delete(gpu_altis.pixels)
		gpu_altis = {}
		desk = {}
		marks = {}
	}
	if desk.background == nil {testing.expect(t, false); return}
	v: Preview
	defer destroy_preview(&v)
	source := #load("../../core/project/starter.sqm")
	data := make([]u8, len(source))
	copy(data, source)
	if !open_data(&v, "Survey.Altis/mission.sqm", data) {testing.expect(t, false); return}
	desk.mode = .Relief
	desk.camera = {
		center   = {3893, 13562},
		distance = 165,
		pitch    = 0.56,
		yaw      = 0.38,
	}
	_ = scene_available(&scenery)
	finish_scenery(&scenery)
	if !scene_available(&scenery) {testing.expect(t, false); return}
	start := sdl.GetTicksNS()
	if !draw_preview(&v, r) {testing.expect(t, false, string(sdl.GetError())); return}
	area := camera_area(layout())
	fmt.printf(
		"%s %s window %dx%d scene %dx%d first draw %.2f ms\n",
		sdl.GetCurrentVideoDriver(),
		gpu_description(r),
		desk.w,
		desk.h,
		area.w,
		area.h,
		f64(sdl.GetTicksNS() - start) / 1e6,
	)
	for phase, i in ([3]string{"orbit", "zoom", "pan"}) {
		if !visible_sample(
			&v,
			r,
			phase,
			i,
		) {testing.expect(t, false, string(sdl.GetError())); return}
	}
	testing.expect(t, scenery.drawn > 0 && scenery.gpu.active)
	testing.expect(t, scenery.patch.image.width > 0 && scenery.cover.initialized)
	testing.expect(t, scenery.gpu.ground.close.width > 0)
}

visible_sample :: proc(v: ^Preview, r: ^sdl.Renderer, phase: string, mode: int) -> bool {
	interval :: 1_000_000_000 / 60
	times: [180]f64
	late, pending := 0, 0
	total := sdl.GetTicksNS()
	for &ms, i in times {
		start := sdl.GetTicksNS()
		e: sdl.Event
		for sdl.PollEvent(&e) {
			if e.type == .QUIT || e.type == .WINDOW_CLOSE_REQUESTED {
				fmt.eprintln(phase, i, "Window closed")
				return false
			}
		}
		if sdl.GetWindowFlags(desk.window) & {.HIDDEN, .MINIMIZED} != {} {
			fmt.eprintln(phase, i, "Window hidden or minimized")
			return false
		}
		switch mode {
		case 0:
			desk.camera.yaw = 0.38 + 0.002 * f64(i)
		case 1:
			f := min(1.0, f64(i) / 24)
			desk.camera.distance = 165 - 151 * f
			desk.camera.pitch = 0.56 - 0.27 * f
			desk.camera.center.x = 3893 + 0.4 * f64(i)
		case 2:
			desk.camera.center.x = 3965 + 0.8 * f64(i)
		}
		if !draw_preview(v, r) {fmt.eprintln(phase, i, "Editor draw failed"); return false}
		if scenery.gpu.pending {pending += 1}
		free_all(context.temp_allocator)
		elapsed := sdl.GetTicksNS() - start
		ms = f64(elapsed) / 1e6
		if elapsed > interval {late += 1} else {sdl.DelayPrecise(interval - elapsed)}
	}
	wall := f64(sdl.GetTicksNS() - total) / 1e9
	slice.sort(times[:])
	fmt.printf(
		"%s %.2f FPS work ms p50 %.2f p95 %.2f p99 %.2f max %.2f late %d/%d pending %d objects %d RSS %.1f MiB\n",
		phase,
		len(times) / wall,
		times[90],
		times[170],
		times[178],
		times[179],
		late,
		len(times),
		pending,
		scenery.drawn,
		f64(resident_bytes()) / 1048576,
	)
	return true
}
