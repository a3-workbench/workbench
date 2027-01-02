// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/paa"
import "../../core/raster"
import "core:fmt"
import "core:math"
import sdl "vendor:sdl3"

GPU_Vertex :: struct {
	pos:    [3]f32,
	uv:     [2]f32,
	normal: [3]f32,
}
GPU_Instance :: struct {
	pose:  Placement,
	color: [4]f32,
}
GPU_Draw :: struct {
	key:       u64,
	vertices:  []GPU_Vertex,
	instances: []GPU_Instance,
	image:     paa.Image,
}
GPU_Frame :: struct {
	ground_images:                  [3]u64,
	width, height, samples, shadow: int,
	uniforms:                       [8][4]f32,
	draws:                          []GPU_Draw,
	pixels:                         []raster.Pixel,
}

// A fullscreen triangle sits behind the terrain. Negative alpha values
// select terrain layers. Zero denotes the sky and positive values are models.
gpu_sky := [3]GPU_Vertex{{pos = {-1, -1, 0}}, {pos = {3, -1, 0}}, {pos = {-1, 3, 0}}}
gpu_horizon: [1]GPU_Instance

GPU_Scene :: struct {
	light:          Daylight,
	lens:           Placement_Lens,
	active, failed: bool,
	pending:        bool,
	ground:         GPU_Ground,
	draws:          [dynamic]GPU_Draw,
	camera:         Relief_Camera,
}

gpu_release :: proc(g: ^GPU_Scene) {
	gpu_vk_close()
	gpu_gl_close()
	delete(g.ground.vertices)
	delete(g.ground.paved)
	delete(g.ground.close.pixels)
	delete(g.ground.atlas.pixels)
	delete(g.draws)
	g^ = {}
}

gpu_fallback :: proc(s: ^Scenery) {
	fmt.eprintln("Hardware scene unavailable, using software:", sdl.GetError())
	if s.texture != nil {sdl.DestroyTexture(s.texture); s.texture = nil}
	stop_streams(s)
	gpu_release(&s.gpu)
	s.gpu.failed = true
	raster.destroy(&s.canvas)
	s.faces, s.drawn = 0, 0
}

gpu_description :: proc(r: ^sdl.Renderer) -> string {
	if scenery.gpu.failed || !gpu_supported(r) {return "Software"}
	if string(sdl.GetRendererName(r)) == "opengl" {return "OpenGL"}
	return "Vulkan"
}

gpu_supported :: proc(r: ^sdl.Renderer) -> bool {
	name := string(sdl.GetRendererName(r))
	return name == "gpu" || name == "opengl"
}

gpu_frame :: proc(s: ^Scenery, c: ^Relief_Camera) -> GPU_Frame {
	f := GPU_Frame {
		width  = s.canvas.width,
		height = s.canvas.height,
		pixels = s.canvas.pixels,
	}
	samples := [3]int{2, 4, 1}
	maps := [3]int{1024, 2048, 0}
	haze := [3]f32{0.00032, 0.00075, 0}
	f.samples = samples[desk.prefs.aa]
	f.shadow = maps[desk.prefs.shadows]
	light := s.gpu.light
	if c.radius > 1200 || light.sun.y <= 0.015 {f.shadow = 0}
	f.uniforms[5] = {light.sun.x, light.sun.y, light.sun.z, light.cover}
	f.uniforms[6] = {light.fog, light.rain, light.drift, 1}
	f.uniforms[7] = s.gpu.lens.uniform

	f.uniforms[0] = {f32(c.eye.x), f32(c.altitude), f32(c.eye.y), 1 if underwater_view else 0}
	f.uniforms[1] = {f32(c.forward.x), f32(c.forward.y), f32(c.sine), f32(c.cosine)}
	f.uniforms[2] = {f32(c.focal / c.half_w), f32(c.focal / c.half_h), 0, 0}
	f.uniforms[4].x = haze[desk.prefs.haze]
	f.uniforms[4].y = f32(f.samples)
	f.uniforms[4].w = f32(c.focal)
	f.uniforms[4].z = s.camera.ceiling
	if s.gpu.lens.id != 0 {f.uniforms[4].z = s.gpu.lens.ceiling}
	if f.shadow > 0 {
		center := s.camera.center
		h, _ := relief_sample(active_heights(), center, c.grid)
		plane := light_plane(light.sun, center, h)
		span := clamp(f32(c.radius) * 2.4, 62, 1400)
		texel := span / f32(f.shadow)
		for &p in plane {p = math.floor(p / texel) * texel - span / 2}
		f.uniforms[2].z = 1 / f32(f.shadow)
		f.uniforms[2].w = texel
		f.uniforms[3] = {plane.x, plane.y, 1 / span, f32(h)}
	}
	return f
}

gpu_present :: proc(s: ^Scenery, r: ^sdl.Renderer, a: Region) -> bool {
	g := &s.gpu
	if g.failed || !gpu_supported(r) {return false}
	if s.ready {return g.active}
	cam := s.camera
	c, valid := relief_camera(a, active_heights(), cam.center, cam.distance, cam.yaw, cam.pitch)
	if !valid {return false}
	vk := string(sdl.GetRendererName(r)) == "gpu"
	if s.texture == nil {
		s.texture = sdl.CreateTexture(
			r,
			.RGBA32,
			.TARGET if vk else .STREAMING,
			i32(a.w),
			i32(a.h),
		)
		if s.texture == nil {return false}
		sdl.SetTextureBlendMode(s.texture, sdl.BLENDMODE_NONE)
	}
	f := gpu_frame(s, &c)
	g.pending = false
	finish_models(s)
	cover := gpu_cover(s, &c)
	clear(&g.draws)
	gpu_land(s, &c, cover, &g.draws)
	f.ground_images = s.gpu.ground.images

	models := gpu_collect(s, &c, cover)
	start_models(s)
	append(&g.draws, ..models)
	append(&g.draws, GPU_Draw{key = 1, vertices = gpu_sky[:], instances = gpu_horizon[:]})
	f.draws = g.draws[:]
	ok := false
	if vk {ok = gpu_vk_render(r, s.texture, &f)} else {ok = gpu_gl_render(r, s.texture, &f)}
	if !ok {return false}
	g.camera = c
	g.active = true
	s.ready = true
	return true
}
