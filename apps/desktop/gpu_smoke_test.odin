// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/raster"
import "core:os"
import "core:testing"
import sdl "vendor:sdl3"

// Run in isolation on a native desktop with A3WB_TEST_GPU=gpu or opengl.
// Two overlapping triangles check depth, orientation and transparent clear.
// Change sample count and shadow size while reusing both cached meshes.
@(test)
tests_gpu_scene :: proc(t: ^testing.T) {
	driver := os.get_env("A3WB_TEST_GPU", context.temp_allocator)
	if driver == "" {return}
	if driver != "gpu" && driver != "opengl" {
		testing.expect(t, false, "A3WB_TEST_GPU must be gpu or opengl")
		return
	}
	if !sdl.Init({.VIDEO}) {testing.expect(t, false, string(sdl.GetError())); return}
	defer sdl.Quit()
	name: cstring = "opengl"
	if driver == "gpu" {
		name = "gpu"
		sdl.SetHint(sdl.HINT_GPU_DRIVER, "vulkan")
	}
	w := sdl.CreateWindow("GPU test", 64, 64, {.HIDDEN})
	if w == nil {testing.expect(t, false, string(sdl.GetError())); return}
	defer sdl.DestroyWindow(w)
	r := sdl.CreateRenderer(w, name)
	if r == nil {testing.expect(t, false, string(sdl.GetError())); return}
	defer sdl.DestroyRenderer(r)
	target := sdl.CreateTexture(r, .RGBA32, .TARGET, 64, 64)
	if target == nil {testing.expect(t, false, string(sdl.GetError())); return}
	defer sdl.DestroyTexture(target)
	defer gpu_vk_close()
	defer gpu_gl_close()
	vs := [3]GPU_Vertex{{pos = {-2, 0, 2}}, {pos = {2, 0, 2}}, {pos = {0, 2, 2}}}
	near := [1]GPU_Instance{{pose = {{1, 0, 0}, {0, 1, 0}, {0, 0, 1}, {}}, color = {1, 1, 1, 1}}}
	far := near
	far[0].pose[3][2] = 0.5
	far[0].color = {0, 1, 0, 1}
	red := [16]u8{255, 0, 0, 255, 255, 0, 0, 255, 255, 0, 0, 255, 255, 0, 0, 255}
	ds := [2]GPU_Draw {
		{key = 1, vertices = vs[:], instances = near[:], image = {2, 2, red[:]}},
		{key = 2, vertices = vs[:], instances = far[:]},
	}
	pixels := [64 * 64]raster.Pixel{}
	f := GPU_Frame {
		width  = 64,
		height = 64,
		draws  = ds[:],
		pixels = pixels[:],
	}
	f.uniforms[1] = {0, 1, 0, 1}
	configs := [3][2]int{{4, 256}, {1, 0}, {2, 128}}
	for config in configs {
		f.samples, f.shadow = config[0], config[1]
		f.uniforms[2] = {1, 1, 1.0 / f32(max(1, f.shadow)), 1}
		ok := gpu_vk_render(r, target, &f) if driver == "gpu" else gpu_gl_render(r, target, &f)
		if !ok {testing.expect(t, false, string(sdl.GetError())); return}
		gpu_check_pixels(t, r, target)
	}
}

gpu_check_pixels :: proc(t: ^testing.T, r: ^sdl.Renderer, target: ^sdl.Texture) {
	if !sdl.SetRenderTarget(r, target) {testing.expect(t, false, string(sdl.GetError())); return}
	defer sdl.SetRenderTarget(r, nil)
	p := sdl.RenderReadPixels(r, nil)
	if p == nil {testing.expect(t, false, string(sdl.GetError())); return}
	defer sdl.DestroySurface(p)
	c: [4]u8
	testing.expect(t, sdl.ReadSurfacePixel(p, 32, 16, &c[0], &c[1], &c[2], &c[3]))
	testing.expect(
		t,
		c[0] > 80 && c[1] < 10 && c[3] == 255,
		"Expected nearer red triangle above centre",
	)
	testing.expect(t, sdl.ReadSurfacePixel(p, 32, 48, &c[0], &c[1], &c[2], &c[3]))
	testing.expect(t, c[3] == 0, "Expected transparent background below centre")
}
