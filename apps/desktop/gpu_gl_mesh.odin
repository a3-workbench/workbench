// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/paa"
import gl "vendor:OpenGL"

GL_Mesh :: struct {
	array, buffer, texture, instances: u32,
	bytes:                             int,
	last, uploaded:                    u64,
}

gpu_gl_free_mesh :: proc(mesh: GL_Mesh) {
	m := mesh
	gl.DeleteTextures(1, &m.texture)
	gl.DeleteBuffers(1, &m.buffer)
	gl.DeleteBuffers(1, &m.instances)
	gl.DeleteVertexArrays(1, &m.array)
}

gpu_gl_image :: proc(id: u32, image: paa.Image) {
	gl.BindTexture(gl.TEXTURE_2D, id)
	w, h := image.width, image.height
	if w > 0 && h > 0 && len(image.pixels) >= 4 * w * h {
		gl.TexImage2D(
			gl.TEXTURE_2D,
			0,
			gl.RGBA8,
			i32(w),
			i32(h),
			0,
			gl.RGBA,
			gl.UNSIGNED_BYTE,
			raw_data(image.pixels),
		)
		gl.GenerateMipmap(gl.TEXTURE_2D)
		gl.TexParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.LINEAR_MIPMAP_LINEAR)
	} else {
		white: u32 = 0xffffffff
		gl.TexImage2D(gl.TEXTURE_2D, 0, gl.RGBA8, 1, 1, 0, gl.RGBA, gl.UNSIGNED_BYTE, &white)
		gl.TexParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.LINEAR)
	}
}

gpu_gl_mesh :: proc(m: ^GL_Mesh, d: GPU_Draw, upload_image := true) {
	if m.array == 0 {
		gl.GenVertexArrays(1, &m.array)
		gl.BindVertexArray(m.array)
		gl.GenBuffers(1, &m.buffer)
		gl.BindBuffer(gl.ARRAY_BUFFER, m.buffer)
		gl.VertexAttribPointer(0, 3, gl.FLOAT, false, size_of(GPU_Vertex), 0)
		gl.VertexAttribPointer(
			1,
			2,
			gl.FLOAT,
			false,
			size_of(GPU_Vertex),
			offset_of(GPU_Vertex, uv),
		)
		gl.VertexAttribPointer(
			2,
			3,
			gl.FLOAT,
			false,
			size_of(GPU_Vertex),
			offset_of(GPU_Vertex, normal),
		)
		gl.GenBuffers(1, &m.instances)
		gl.BindBuffer(gl.ARRAY_BUFFER, m.instances)
		for i in 0 ..< 4 {
			gl.VertexAttribPointer(
				u32(i + 3),
				3,
				gl.FLOAT,
				false,
				size_of(GPU_Instance),
				uintptr(i * size_of([3]f32)),
			)
		}
		gl.VertexAttribPointer(
			7,
			4,
			gl.FLOAT,
			false,
			size_of(GPU_Instance),
			offset_of(GPU_Instance, color),
		)
		for i in u32(0) ..< 8 {
			gl.EnableVertexAttribArray(i)
			if i >= 3 {gl.VertexAttribDivisor(i, 1)}
		}
		gl.GenTextures(1, &m.texture)
	}
	gl.BindBuffer(gl.ARRAY_BUFFER, m.buffer)
	usage: u32 = gl.STREAM_DRAW if d.key == 0 else gl.STATIC_DRAW
	gl.BufferData(
		gl.ARRAY_BUFFER,
		len(d.vertices) * size_of(GPU_Vertex),
		raw_data(d.vertices),
		usage,
	)
	if upload_image {gpu_gl_image(m.texture, d.image)}
}

gpu_gl_batches :: proc(g: ^GL_Scene, draws: []GPU_Draw) {
	for d in draws {
		if len(d.vertices) == 0 || len(d.instances) == 0 {continue}
		m := &g.stream
		if d.key == 0 {
			gpu_gl_mesh(m, d)
		} else {
			if d.key not_in g.meshes {
				g.meshes[d.key] = {}
				gpu_gl_mesh(&g.meshes[d.key], d)
			}
			m = &g.meshes[d.key]
		}
		gl.BindVertexArray(m.array)
		gl.BindTexture(gl.TEXTURE_2D, m.texture)
		sampler: u32
		nearest := desk.prefs.filter == 1 if d.key >> 63 != 0 else desk.prefs.sampling == 1
		if nearest {sampler = g.nearest}
		gl.BindSampler(0, sampler)
		if m.uploaded != g.frame || d.key == 0 {
			m.bytes =
				len(d.vertices) * size_of(GPU_Vertex) +
				len(d.instances) * size_of(GPU_Instance) +
				len(d.image.pixels) * 4 / 3
			m.uploaded = g.frame
			m.last = g.frame
			gl.BindBuffer(gl.ARRAY_BUFFER, m.instances)
			gl.BufferData(
				gl.ARRAY_BUFFER,
				len(d.instances) * size_of(GPU_Instance),
				raw_data(d.instances),
				gl.STREAM_DRAW,
			)
		}
		gl.DrawArraysInstanced(gl.TRIANGLES, 0, i32(len(d.vertices)), i32(len(d.instances)))
	}
}

GL_Shadow :: struct {
	fbo, depth, white: u32,
	size:              int,
}

gpu_gl_shadow :: proc(g: ^GL_Scene, f: ^GPU_Frame) -> bool {
	s := &g.shadow
	gl.ActiveTexture(gl.TEXTURE1)
	if s.white == 0 {
		gl.GenTextures(1, &s.white)
		gpu_gl_image(s.white, {})
	}
	gl.BindTexture(gl.TEXTURE_2D, s.white)
	gl.ActiveTexture(gl.TEXTURE0)
	if f.shadow < 1 {return true}
	if s.fbo == 0 {
		gl.GenFramebuffers(1, &s.fbo)
		gl.GenTextures(1, &s.depth)
	}
	gl.BindFramebuffer(gl.FRAMEBUFFER, s.fbo)
	if s.size != f.shadow {
		gl.BindTexture(gl.TEXTURE_2D, s.depth)
		gl.TexImage2D(
			gl.TEXTURE_2D,
			0,
			gl.DEPTH_COMPONENT24,
			i32(f.shadow),
			i32(f.shadow),
			0,
			gl.DEPTH_COMPONENT,
			gl.UNSIGNED_INT,
			nil,
		)
		gl.TexParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.NEAREST)
		gl.TexParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.NEAREST)
		gl.TexParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE)
		gl.TexParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE)
		gl.FramebufferTexture2D(gl.FRAMEBUFFER, gl.DEPTH_ATTACHMENT, gl.TEXTURE_2D, s.depth, 0)
		gl.DrawBuffer(gl.NONE)
		gl.ReadBuffer(gl.NONE)
		if gl.CheckFramebufferStatus(gl.FRAMEBUFFER) != gl.FRAMEBUFFER_COMPLETE {return false}
		s.size = f.shadow
	}
	gl.Viewport(0, 0, i32(s.size), i32(s.size))
	gl.Clear(gl.DEPTH_BUFFER_BIT)
	uniforms := f.uniforms
	uniforms[7][0] = 1
	gl.Uniform4fv(g.camera, len(uniforms), &uniforms[0][0])
	gpu_gl_batches(g, f.draws)
	gl.ActiveTexture(gl.TEXTURE1)
	gl.BindTexture(gl.TEXTURE_2D, s.depth)
	gl.ActiveTexture(gl.TEXTURE0)
	return true
}

// Drop old terrain before uploading a replacement. Retain recently hidden
// models only while the estimated mesh and texture budget permits.
gpu_gl_expire :: proc(g: ^GL_Scene, draws: []GPU_Draw) {
	remaining := 192 * 1024 * 1024
	for d in draws {
		if d.key in g.meshes {
			m := &g.meshes[d.key]
			m.last = g.frame
			remaining -= m.bytes
		}
	}
	clear(&g.expired)
	for k, m in g.meshes {
		if m.last == g.frame {continue}
		if k >> 63 != 0 || g.frame - m.last > 8 || m.bytes > remaining {
			append(&g.expired, k)
		} else {
			remaining -= m.bytes
		}
	}
	for k in g.expired {
		gpu_gl_free_mesh(g.meshes[k])
		delete_key(&g.meshes, k)
	}
}

// Panning shifts the grid more frequently than its three material layers.
// Reuse the layer's VAO and texture, replacing only the changed data.
gpu_gl_ground :: proc(g: ^GL_Scene, f: ^GPU_Frame) {
	for d in f.draws {
		if d.key >> 63 == 0 {continue}
		i := int(d.key & 3)
		if i >= len(g.ground_keys) {continue}
		old := g.ground_keys[i]
		changed := g.ground_images[i] != f.ground_images[i]
		if old in g.meshes {
			if old != d.key {
				mesh := g.meshes[old]
				delete_key(&g.meshes, old)
				gpu_gl_mesh(&mesh, d, changed)
				g.meshes[d.key] = mesh
			} else if changed {
				gpu_gl_image(g.meshes[old].texture, d.image)
			}
		}
		g.ground_keys[i] = d.key
		g.ground_images[i] = f.ground_images[i]
	}
}
