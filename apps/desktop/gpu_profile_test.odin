// SPDX-License-Identifier: MPL-2.0
package main

import "core:fmt"
import "core:os"
import "core:slice"
import "core:testing"
import sdl "vendor:sdl3"

@(test)
gpu_profile :: proc(t: ^testing.T) {
	root := os.get_env("A3WB_GPU_ALTIS", context.temp_allocator)
	if root == "" {return}
	if !sdl.Init({.VIDEO}) {testing.expect(t, false, string(sdl.GetError())); return}
	defer sdl.Quit()
	a := Region{0, 0, 1280, 720}
	window := sdl.CreateWindow("A3 Workbench benchmark", i32(a.w), i32(a.h), {.HIDDEN})
	if window == nil {testing.expect(t, false, string(sdl.GetError())); return}
	defer sdl.DestroyWindow(window)
	r := create_renderer(window)
	if r == nil {testing.expect(t, false, string(sdl.GetError())); return}
	defer sdl.DestroyRenderer(r)
	if !ui_load(r) {testing.expect(t, false); return}
	defer ui_destroy()
	load_altis_texture(r, root)
	defer {
		release_scenery(&scenery)
		if desk.background != nil {sdl.DestroyTexture(desk.background)}
		delete(desk.heights)
		delete(gpu_altis.pixels)
		gpu_altis = {}
		desk = {}
	}
	_ = scene_available(&scenery)
	finish_scenery(&scenery)
	if !scene_available(&scenery) {testing.expect(t, false); return}
	v: Preview
	desk.camera = {
		center   = {3893, 13562},
		distance = 165,
		pitch    = 0.56,
		yaw      = 0.38,
	}
	driver := string(sdl.GetRendererName(r))
	fmt.eprintln("Renderer", driver)
	// Time initial streaming separately from the steady-state orbit.
	start := sdl.GetTicksNS()
	perspective(&v, r, a)
	testing.expect(t, sdl.RenderPresent(r))
	if !gpu_settle(&v, r, a) {testing.expect(t, false, "Scene failed to settle"); return}
	fmt.printf("Initial streamed view %.2f ms\n", f64(sdl.GetTicksNS() - start) / 1e6)
	profile_views(&v, r, a)
	gpu_orbit(t, &v, r, a)
	gpu_move(t, &v, r, a)
	testing.expect(t, scenery.gpu.active && scenery.drawn > 0)
}

gpu_capture :: proc(t: ^testing.T, v: ^Preview, r: ^sdl.Renderer, a: Region, name: cstring) {
	if os.get_env("A3WB_GPU_CAPTURE", context.temp_allocator) == "1" {
		perspective(v, r, a)
		surface := sdl.RenderReadPixels(r, nil)
		if surface !=
		   nil {defer sdl.DestroySurface(surface); testing.expect(t, sdl.SavePNG(surface, name))}
	}
}

gpu_orbit :: proc(t: ^testing.T, v: ^Preview, r: ^sdl.Renderer, a: Region) {
	times: [120]f64
	total: f64
	for &ms, i in times {
		start := sdl.GetTicksNS()
		desk.camera.yaw = 0.38 + 0.002 * f64(i)
		perspective(v, r, a)
		testing.expect(t, sdl.RenderPresent(r))
		ms = f64(sdl.GetTicksNS() - start) / 1e6
		total += ms
		free_all(context.temp_allocator)
	}
	gpu_capture(t, v, r, a, "viewport.png")
	slice.sort(times[:])
	fmt.printf(
		"Kavala %dx%d, %d objects, %d triangles, mean %.2f ms, p50 %.2f ms, p95 %.2f ms, max %.2f ms\n",
		a.w,
		a.h,
		scenery.drawn,
		scenery.faces,
		total / len(times),
		times[60],
		times[113],
		times[119],
	)
}

gpu_move :: proc(t: ^testing.T, v: ^Preview, r: ^sdl.Renderer, a: Region) {
	for kind in 0 ..< 2 {
		if kind == 1 {desk.camera.distance = 14; desk.camera.pitch = 0.29}
		times: [60]f64
		for &ms, i in times {
			start := sdl.GetTicksNS()
			desk.camera.center.x = 3893 + 0.8 * f64(i)
			perspective(v, r, a)
			testing.expect(t, sdl.RenderPresent(r) && scenery.gpu.active)
			ms = f64(sdl.GetTicksNS() - start) / 1e6
			free_all(context.temp_allocator)
		}
		slice.sort(times[:])
		fmt.printf(
			"Pan %.0f m, p50 %.2f ms, p95 %.2f ms, max %.2f ms\n",
			desk.camera.distance,
			times[30],
			times[56],
			times[59],
		)
	}
	testing.expect(t, gpu_settle(v, r, a))
	testing.expect(t, !scenery.gpu.pending && len(scenery.canvas.pixels) == 0)
	gpu_capture(t, v, r, a, "street.png")
}

gpu_settle :: proc(v: ^Preview, r: ^sdl.Renderer, a: Region) -> bool {
	end := sdl.GetTicksNS() + 10_000_000_000
	for scenery.gpu.pending {
		if sdl.GetTicksNS() >= end {return false}
		sdl.Delay(2)
		perspective(v, r, a)
		if !sdl.RenderPresent(r) {return false}
		free_all(context.temp_allocator)
	}
	return scenery.gpu.active
}
