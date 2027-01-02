// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/paa"
import "core:mem"
import sdl "vendor:sdl3"

VK_Buffer :: struct {
	buffer:   ^sdl.GPUBuffer,
	staging:  ^sdl.GPUTransferBuffer,
	capacity: int,
}

VK_Model :: struct {
	vertices:  VK_Buffer,
	texture:   ^sdl.GPUTexture,
	last_seen: u64,
	bytes:     int,
}

VK_Draw :: struct {
	buffer:                      ^sdl.GPUBuffer,
	texture:                     ^sdl.GPUTexture,
	sampler:                     ^sdl.GPUSampler,
	vertices, instances, offset: u32,
}

vk_buffer_close :: proc(d: ^sdl.GPUDevice, b: VK_Buffer) {
	if b.buffer != nil {sdl.ReleaseGPUBuffer(d, b.buffer)}
	if b.staging != nil {sdl.ReleaseGPUTransferBuffer(d, b.staging)}
}

vk_model_close :: proc(d: ^sdl.GPUDevice, m: VK_Model) {
	vk_buffer_close(d, m.vertices)
	if m.texture != nil {sdl.ReleaseGPUTexture(d, m.texture)}
}

vk_map :: proc(d: ^sdl.GPUDevice, b: ^VK_Buffer, n: int) -> rawptr {
	if n <= 0 || n > 0xffff_ffff {return nil}
	if n > b.capacity {
		vk_buffer_close(d, b^)
		b^ = {
			capacity = n,
		}
		b.buffer = sdl.CreateGPUBuffer(d, {usage = {.VERTEX}, size = u32(n)})
		b.staging = sdl.CreateGPUTransferBuffer(d, {size = u32(n), usage = .UPLOAD})
	}
	if b.buffer == nil || b.staging == nil {return nil}
	return sdl.MapGPUTransferBuffer(d, b.staging, true)
}

vk_copy :: proc(d: ^sdl.GPUDevice, pass: ^sdl.GPUCopyPass, b: ^VK_Buffer, n: int, retain: bool) {
	sdl.UnmapGPUTransferBuffer(d, b.staging)
	sdl.UploadToGPUBuffer(pass, {b.staging, 0}, {b.buffer, 0, u32(n)}, true)
	if !retain {
		sdl.ReleaseGPUTransferBuffer(d, b.staging)
		b.staging = nil
	}
}

vk_texture :: proc(d: ^sdl.GPUDevice, pass: ^sdl.GPUCopyPass, img: paa.Image) -> ^sdl.GPUTexture {
	if img.width <= 0 ||
	   img.height <= 0 ||
	   img.width > 16384 ||
	   img.height > 16384 ||
	   len(img.pixels) != img.width * img.height * 4 {return nil}
	n := len(img.pixels)
	staging := sdl.CreateGPUTransferBuffer(d, {usage = .UPLOAD, size = u32(n)})
	if staging == nil {return nil}
	defer sdl.ReleaseGPUTransferBuffer(d, staging)
	addr := sdl.MapGPUTransferBuffer(d, staging, false)
	if addr == nil {return nil}
	mem.copy(addr, raw_data(img.pixels), n)
	sdl.UnmapGPUTransferBuffer(d, staging)
	w, h := u32(img.width), u32(img.height)
	levels: u32 = 1
	for side := max(w, h); side > 1; side >>= 1 {levels += 1}
	tex := sdl.CreateGPUTexture(
		d,
		{
			type = .D2,
			format = .R8G8B8A8_UNORM,
			usage = {.SAMPLER, .COLOR_TARGET},
			width = w,
			height = h,
			layer_count_or_depth = 1,
			num_levels = levels,
		},
	)
	if tex == nil {return nil}
	sdl.UploadToGPUTexture(pass, {staging, 0, w, h}, {texture = tex, w = w, h = h, d = 1}, false)
	return tex
}

// Instance transforms share one cyclic upload, irrespective of material count.
vk_instances :: proc(s: ^VK_Scene, pass: ^sdl.GPUCopyPass, f: ^GPU_Frame) -> bool {
	n := 0
	for draw in f.draws {n += len(draw.instances) * size_of(GPU_Instance)}
	if n == 0 {return true}
	dst := cast([^]u8)vk_map(s.device, &s.instances, n)
	if dst == nil {return false}
	offset := 0
	for draw in f.draws {
		bytes := len(draw.instances) * size_of(GPU_Instance)
		if bytes > 0 {mem.copy(&dst[offset], raw_data(draw.instances), bytes)}
		offset += bytes
	}
	vk_copy(s.device, pass, &s.instances, n, true)
	return true
}


// Terrain layers share a single mesh. Panning can invalidate the geometry
// without changing any of the much larger satellite or surface textures.
VK_Ground :: struct {
	vertices: VK_Buffer,
	key:      u64,
	images:   [3]^sdl.GPUTexture,
	versions: [3]u64,
}

vk_ground_close :: proc(d: ^sdl.GPUDevice, g: ^VK_Ground) {
	vk_buffer_close(d, g.vertices)
	for image in g.images {if image != nil {sdl.ReleaseGPUTexture(d, image)}}
	g^ = {}
}

vk_material :: proc(s: ^VK_Scene, pass: ^sdl.GPUCopyPass, img: paa.Image) -> ^sdl.GPUTexture {
	tex := vk_texture(s.device, pass, img)
	if tex != nil && (img.width > 1 || img.height > 1) {append(&s.mips, tex)}
	return tex
}

vk_geometry :: proc(
	s: ^VK_Scene,
	pass: ^sdl.GPUCopyPass,
	b: ^VK_Buffer,
	vertices: []GPU_Vertex,
	cycle: bool,
) -> bool {
	n := len(vertices) * size_of(GPU_Vertex)
	dst := vk_map(s.device, b, n)
	if dst == nil {return false}
	mem.copy(dst, raw_data(vertices), n)
	vk_copy(s.device, pass, b, n, cycle)
	return true
}

vk_land :: proc(
	s: ^VK_Scene,
	pass: ^sdl.GPUCopyPass,
	f: ^GPU_Frame,
	draw: GPU_Draw,
	out: ^VK_Draw,
) -> bool {
	g := &s.ground
	layer := int(draw.key & 3)
	if layer >= len(g.images) {return false}
	key := draw.key &~ u64(3)
	if g.key != key {
		if !vk_geometry(s, pass, &g.vertices, draw.vertices, true) {return false}
		g.key = key
	}
	if g.images[layer] == nil || g.versions[layer] != f.ground_images[layer] {
		if g.images[layer] != nil {sdl.ReleaseGPUTexture(s.device, g.images[layer])}
		g.images[layer] = vk_material(s, pass, draw.image)
		if g.images[layer] == nil {return false}
		g.versions[layer] = f.ground_images[layer]
	}
	out.buffer = g.vertices.buffer
	out.texture = g.images[layer]
	if desk.prefs.filter == 1 {out.sampler = s.point}
	return true
}

vk_model :: proc(s: ^VK_Scene, pass: ^sdl.GPUCopyPass, draw: GPU_Draw, out: ^VK_Draw) -> bool {
	if draw.key == 0 {return false}
	if draw.key not_in s.cache {s.cache[draw.key] = VK_Model{}}
	m := &s.cache[draw.key]
	if m.vertices.buffer == nil {
		if !vk_geometry(s, pass, &m.vertices, draw.vertices, false) {return false}
		if len(draw.image.pixels) > 0 {
			m.texture = vk_material(s, pass, draw.image)
			if m.texture == nil {return false}
		}
		// Include the mip chain in the residency estimate.
		m.bytes = m.vertices.capacity + len(draw.image.pixels) * 4 / 3
	}
	m.last_seen = s.frame
	out.buffer = m.vertices.buffer
	out.texture = m.texture if m.texture != nil else s.white
	if desk.prefs.sampling == 1 {out.sampler = s.point}
	return true
}

// Keep visible objects resident. Shed stale models immediately under pressure.
vk_trim :: proc(s: ^VK_Scene) {
	budget :: 256 * 1024 * 1024
	bytes := 0
	for _, m in s.cache {bytes += m.bytes}
	for key, m in s.cache {
		if m.last_seen == s.frame {continue}
		if bytes > budget || s.frame - m.last_seen > 30 {
			bytes -= m.bytes
			vk_model_close(s.device, m)
			delete_key(&s.cache, key)
		}
	}
}

vk_prepare :: proc(s: ^VK_Scene, pass: ^sdl.GPUCopyPass, f: ^GPU_Frame) -> bool {
	if s.white == nil {
		pixels := [4]u8{255, 255, 255, 255}
		s.white = vk_texture(s.device, pass, {1, 1, pixels[:]})
		if s.white == nil {return false}
	}
	if !vk_instances(s, pass, f) {return false}
	offset := 0
	for draw in f.draws {
		if len(draw.instances) == 0 {continue}
		item := VK_Draw {
			sampler   = s.sampler,
			vertices  = u32(len(draw.vertices)),
			instances = u32(len(draw.instances)),
			offset    = u32(offset),
		}
		if draw.key >> 63 != 0 {
			if !vk_land(s, pass, f, draw, &item) {return false}
		} else if !vk_model(s, pass, draw, &item) {return false}
		append(&s.draws, item)
		offset += len(draw.instances) * size_of(GPU_Instance)
	}
	vk_trim(s)
	return true
}

vk_upload :: proc(s: ^VK_Scene, cmd: ^sdl.GPUCommandBuffer, f: ^GPU_Frame) -> bool {
	clear(&s.draws)
	clear(&s.mips)
	s.frame += 1
	pass := sdl.BeginGPUCopyPass(cmd)
	if pass == nil {return false}
	ok := vk_prepare(s, pass, f)
	sdl.EndGPUCopyPass(pass)
	if !ok {return false}
	for tex in s.mips {sdl.GenerateMipmapsForGPUTexture(cmd, tex)}
	return true
}
