// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/raster"
import gl "vendor:OpenGL"
import sdl "vendor:sdl3"

GL_Scene :: struct {
	readback:                   []raster.Pixel,
	ground_keys, ground_images: [3]u64,
	window:                     ^sdl.Window,
	ctx, owner:                 sdl.GLContext,
	attempted:                  bool,
	program, nearest:           u32,
	camera, max_samples:        i32,
	target:                     GL_Target,
	shadow:                     GL_Shadow,
	meshes:                     map[u64]GL_Mesh,
	expired:                    [dynamic]u64,
	stream:                     GL_Mesh,
	frame:                      u64,
}

gl_scene: GL_Scene

// Keep GL state isolated from SDL's own renderer. Share only its output
// texture when both contexts support sharing, otherwise copy via RGBA32.
gpu_gl_open :: proc(g: ^GL_Scene, owner: sdl.GLContext) -> bool {
	if g.attempted {return g.program != 0 && sdl.GL_MakeCurrent(g.window, g.ctx)}
	g.attempted = true
	defer sdl.GL_ResetAttributes()
	sdl.GL_SetAttribute(.CONTEXT_MAJOR_VERSION, 3)
	sdl.GL_SetAttribute(.CONTEXT_MINOR_VERSION, 3)
	sdl.GL_SetAttribute(.CONTEXT_PROFILE_MASK, 1)
	g.window = sdl.CreateWindow("Scene", 16, 16, {.OPENGL, .HIDDEN})
	if g.window == nil {return false}
	if owner != nil {
		sdl.GL_SetAttribute(.SHARE_WITH_CURRENT_CONTEXT, 1)
		g.ctx = sdl.GL_CreateContext(g.window)
		if g.ctx != nil {g.owner = owner}
		sdl.GL_SetAttribute(.SHARE_WITH_CURRENT_CONTEXT, 0)
	}
	if g.ctx == nil {g.ctx = sdl.GL_CreateContext(g.window)}
	if g.ctx == nil {return false}
	gl.load_up_to(3, 3, sdl.gl_set_proc_address)
	major, minor: i32
	gl.GetIntegerv(gl.MAJOR_VERSION, &major)
	gl.GetIntegerv(gl.MINOR_VERSION, &minor)
	if major * 10 + minor < 33 {return false}
	gl.GetIntegerv(gl.MAX_SAMPLES, &g.max_samples)
	vs :: "#version 330 core\n" + #load("shaders/scene.vert", string)
	fs :: "#version 330 core\n" + #load("shaders/scene.frag", string)
	program, ok := gl.load_shaders_source(vs, fs)
	if !ok {return false}
	gl.UseProgram(program)
	g.camera = gl.GetUniformLocation(program, "u[0]")
	if g.camera < 0 {return false}
	gl.Uniform1i(gl.GetUniformLocation(program, "tex"), 0)
	gl.Uniform1i(gl.GetUniformLocation(program, "shadowMap"), 1)
	gl.Enable(gl.DEPTH_TEST)
	gl.GenSamplers(1, &g.nearest)
	gl.SamplerParameteri(g.nearest, gl.TEXTURE_MIN_FILTER, gl.NEAREST)
	gl.SamplerParameteri(g.nearest, gl.TEXTURE_MAG_FILTER, gl.NEAREST)
	g.meshes = make(map[u64]GL_Mesh)
	g.program = program
	return true
}

gpu_gl_close :: proc() {
	g := &gl_scene
	// Destroying a shared context leaves shared objects alive until explicitly deleted.
	if g.ctx != nil {
		window, ctx := sdl.GL_GetCurrentWindow(), sdl.GL_GetCurrentContext()
		if g.program != 0 && sdl.GL_MakeCurrent(g.window, g.ctx) {
			for _, mesh in g.meshes {gpu_gl_free_mesh(mesh)}
			gpu_gl_free_mesh(g.stream)
			gpu_gl_free_target(&g.target)
			gl.DeleteTextures(1, &g.shadow.depth)
			gl.DeleteTextures(1, &g.shadow.white)
			gl.DeleteFramebuffers(1, &g.shadow.fbo)
			gl.DeleteSamplers(1, &g.nearest)
			gl.DeleteProgram(g.program)
			sdl.GL_MakeCurrent(window, ctx)
		}
		sdl.GL_DestroyContext(g.ctx)
	}
	if g.window != nil {sdl.DestroyWindow(g.window)}
	delete(g.readback)
	delete(g.expired)
	delete(g.meshes)
	g^ = {}
}

gpu_gl_render :: proc(r: ^sdl.Renderer, target: ^sdl.Texture, f: ^GPU_Frame) -> bool {
	g := &gl_scene
	if !sdl.FlushRenderer(r) {return false}
	window, ctx := sdl.GL_GetCurrentWindow(), sdl.GL_GetCurrentContext()
	id := u32(
		sdl.GetNumberProperty(
			sdl.GetTextureProperties(target),
			sdl.PROP_TEXTURE_OPENGL_TEXTURE_NUMBER,
			0,
		),
	)
	if window != sdl.GetRenderWindow(r) {id = 0}
	owner := ctx if id != 0 else nil
	// SDL's compatibility context can be older than GL 3.2. Use GPU-side
	// ordering on drivers with ARB_sync and block only on legacy drivers.
	sync :=
		owner != nil &&
		sdl.GL_ExtensionSupported("GL_ARB_sync") &&
		sdl.GL_GetProcAddress("glWaitSync") != nil &&
		sdl.GL_GetProcAddress("glDeleteSync") != nil
	before, after: gl.sync_t
	if owner != nil {
		if sync {
			fence := cast(proc "c" (_: u32, _: u32) -> gl.sync_t)sdl.GL_GetProcAddress(
				"glFenceSync",
			)
			flush := cast(proc "c" ())sdl.GL_GetProcAddress("glFlush")
			if fence != nil && flush != nil {
				before = fence(gl.SYNC_GPU_COMMANDS_COMPLETE, 0)
				flush()
			}
		}
		if before == nil {
			finish := cast(proc "c" ())sdl.GL_GetProcAddress("glFinish")
			if finish != nil {finish()} else {owner = nil}
		}
	}
	ok, shared: bool
	{
		defer {
			sdl.GL_MakeCurrent(window, ctx)
			if after != nil {
				wait := cast(proc "c" (_: gl.sync_t, _: u32, _: u64))sdl.GL_GetProcAddress(
					"glWaitSync",
				)
				wait(after, 0, gl.TIMEOUT_IGNORED)
			}
			if before != nil || after != nil {
				release := cast(proc "c" (_: gl.sync_t))sdl.GL_GetProcAddress("glDeleteSync")
				if before != nil {release(before)}
				if after != nil {release(after)}
			}
		}
		if !gpu_gl_open(g, owner) {return false}
		if owner == nil || owner != g.owner {id = 0}
		if id != 0 && before != nil {gl.WaitSync(before, 0, gl.TIMEOUT_IGNORED)}
		ok, shared = gpu_gl_draw(g, f, id)
		if shared {
			if before != nil {after = gl.FenceSync(gl.SYNC_GPU_COMMANDS_COMPLETE, 0)}
			if after == nil {gl.Finish()} else {gl.Flush()}
		}
	}
	if !ok {return false}
	return shared || sdl.UpdateTexture(target, nil, raw_data(f.pixels), i32(f.width * 4))
}

GL_Target :: struct {
	width, height, samples:             i32,
	scene, resolve, color, depth, copy: u32,
}

gpu_gl_free_target :: proc(t: ^GL_Target) {
	gl.DeleteFramebuffers(1, &t.scene)
	gl.DeleteFramebuffers(1, &t.resolve)
	gl.DeleteRenderbuffers(1, &t.color)
	gl.DeleteRenderbuffers(1, &t.depth)
	gl.DeleteRenderbuffers(1, &t.copy)
	t^ = {}
}

gpu_gl_attachment :: proc(t: ^GL_Target, id: ^u32, format, attachment: u32, samples: i32) {
	gl.GenRenderbuffers(1, id)
	gl.BindRenderbuffer(gl.RENDERBUFFER, id^)
	gl.RenderbufferStorageMultisample(gl.RENDERBUFFER, samples, format, t.width, t.height)
	gl.FramebufferRenderbuffer(gl.FRAMEBUFFER, attachment, gl.RENDERBUFFER, id^)
}

gpu_gl_target :: proc(t: ^GL_Target, w, h, samples: i32) -> bool {
	if t.width == w && t.height == h && t.samples == samples {return true}
	gpu_gl_free_target(t)
	t.width, t.height, t.samples = w, h, samples
	gl.GenFramebuffers(1, &t.scene)
	gl.BindFramebuffer(gl.FRAMEBUFFER, t.scene)
	gpu_gl_attachment(t, &t.color, gl.RGBA8, gl.COLOR_ATTACHMENT0, samples)
	gpu_gl_attachment(t, &t.depth, gl.DEPTH_COMPONENT24, gl.DEPTH_ATTACHMENT, samples)
	if gl.CheckFramebufferStatus(gl.FRAMEBUFFER) != gl.FRAMEBUFFER_COMPLETE {
		gpu_gl_free_target(t)
		return false
	}
	gl.GenFramebuffers(1, &t.resolve)
	return true
}

gpu_gl_draw :: proc(g: ^GL_Scene, f: ^GPU_Frame, id: u32) -> (bool, bool) {
	t := &g.target
	w, h := i32(f.width), i32(f.height)
	samples := min(i32(f.samples), g.max_samples)
	if samples <= 1 {samples = 0}
	if !gpu_gl_target(t, w, h, samples) && !gpu_gl_target(t, w, h, 0) {return false, false}
	g.frame += 1
	gpu_gl_ground(g, f)
	gpu_gl_expire(g, f.draws)
	gl.Disable(gl.SAMPLE_ALPHA_TO_COVERAGE)
	if !gpu_gl_shadow(g, f) {return false, false}
	gl.BindFramebuffer(gl.FRAMEBUFFER, t.scene)
	gl.Viewport(0, 0, w, h)
	gl.Clear(gl.COLOR_BUFFER_BIT | gl.DEPTH_BUFFER_BIT)
	gl.Uniform4fv(g.camera, len(f.uniforms), &f.uniforms[0][0])
	if t.samples > 1 {gl.Enable(gl.SAMPLE_ALPHA_TO_COVERAGE)}
	gpu_gl_batches(g, f.draws)

	gl.BindFramebuffer(gl.DRAW_FRAMEBUFFER, t.resolve)
	if id != 0 && gl.IsTexture(id) {
		gl.FramebufferTexture2D(gl.DRAW_FRAMEBUFFER, gl.COLOR_ATTACHMENT0, gl.TEXTURE_2D, id, 0)
		defer gl.FramebufferTexture2D(
			gl.DRAW_FRAMEBUFFER,
			gl.COLOR_ATTACHMENT0,
			gl.TEXTURE_2D,
			0,
			0,
		)
		if gl.CheckFramebufferStatus(gl.DRAW_FRAMEBUFFER) == gl.FRAMEBUFFER_COMPLETE {
			gl.BlitFramebuffer(0, 0, w, h, 0, h, w, 0, gl.COLOR_BUFFER_BIT, gl.NEAREST)
			return gl.GetError() == gl.NO_ERROR, true
		}
	}
	if len(f.pixels) < f.width * f.height {
		if len(g.readback) !=
		   f.width *
			   f.height {delete(g.readback); g.readback = make([]raster.Pixel, f.width * f.height)}
		f.pixels = g.readback
	}
	gl.BindFramebuffer(gl.FRAMEBUFFER, t.resolve)
	if t.copy == 0 {gpu_gl_attachment(t, &t.copy, gl.RGBA8, gl.COLOR_ATTACHMENT0, 0)}
	gl.FramebufferRenderbuffer(gl.FRAMEBUFFER, gl.COLOR_ATTACHMENT0, gl.RENDERBUFFER, t.copy)
	if gl.CheckFramebufferStatus(gl.FRAMEBUFFER) != gl.FRAMEBUFFER_COMPLETE {return false, false}
	gl.BindFramebuffer(gl.READ_FRAMEBUFFER, t.scene)
	gl.BlitFramebuffer(0, 0, w, h, 0, h, w, 0, gl.COLOR_BUFFER_BIT, gl.NEAREST)
	gl.BindFramebuffer(gl.READ_FRAMEBUFFER, t.resolve)
	gl.ReadPixels(0, 0, w, h, gl.RGBA, gl.UNSIGNED_BYTE, raw_data(f.pixels))
	return gl.GetError() == gl.NO_ERROR, false
}
