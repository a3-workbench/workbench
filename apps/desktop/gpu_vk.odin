// SPDX-License-Identifier: MPL-2.0
package main

import sdl "vendor:sdl3"

// The SDL renderer owns the Vulkan device and the resolved scene texture.
// Submit to its queue before SDL composites the scene and editor overlays.
VK_Scene :: struct {
	device:             ^sdl.GPUDevice,
	pipeline:           ^sdl.GPUGraphicsPipeline,
	shadow_pipeline:    ^sdl.GPUGraphicsPipeline,
	shadow, white:      ^sdl.GPUTexture,
	shadow_size:        int,
	mips:               [dynamic]^sdl.GPUTexture,
	nearest:            ^sdl.GPUSampler,
	sampler:            ^sdl.GPUSampler,
	depth, multisample: ^sdl.GPUTexture,
	width, height:      int,
	samples:            sdl.GPUSampleCount,
	depth_format:       sdl.GPUTextureFormat,
	cache:              map[u64]VK_Model,
	ground:             VK_Ground,
	point:              ^sdl.GPUSampler,
	instances:          VK_Buffer,
	frame:              u64,
	draws:              [dynamic]VK_Draw,
}

vk_scene: VK_Scene

gpu_vk_close :: proc() {
	s := &vk_scene
	d := s.device
	if d == nil {return}
	vk_targets_close(s)
	if s.sampler != nil {sdl.ReleaseGPUSampler(d, s.sampler)}
	for _, m in s.cache {vk_model_close(d, m)}
	vk_ground_close(d, &s.ground)
	if s.point != nil {sdl.ReleaseGPUSampler(d, s.point)}
	vk_buffer_close(d, s.instances)
	delete(s.mips)
	if s.white != nil {sdl.ReleaseGPUTexture(d, s.white)}
	if s.nearest != nil {sdl.ReleaseGPUSampler(d, s.nearest)}
	delete(s.cache)
	delete(s.draws)
	s^ = {}
}

vk_targets_close :: proc(s: ^VK_Scene) {
	if s.shadow != nil {sdl.ReleaseGPUTexture(s.device, s.shadow)}
	if s.shadow_pipeline != nil {sdl.ReleaseGPUGraphicsPipeline(s.device, s.shadow_pipeline)}
	s.shadow, s.shadow_pipeline = nil, nil
	if s.depth != nil {sdl.ReleaseGPUTexture(s.device, s.depth)}
	if s.multisample != nil {sdl.ReleaseGPUTexture(s.device, s.multisample)}
	if s.pipeline != nil {sdl.ReleaseGPUGraphicsPipeline(s.device, s.pipeline)}
	s.depth, s.multisample, s.pipeline = nil, nil, nil
}

vk_pipeline :: proc(s: ^VK_Scene, shadow: bool) -> ^sdl.GPUGraphicsPipeline {
	vert := #load("shaders/scene.vert.spv")
	frag := #load("shaders/scene.frag.spv")
	vs := sdl.CreateGPUShader(
		s.device,
		{
			code_size = uint(len(vert)),
			code = raw_data(vert),
			entrypoint = "main",
			format = {.SPIRV},
			stage = .VERTEX,
			num_uniform_buffers = 1,
		},
	)
	if vs == nil {return nil}
	defer sdl.ReleaseGPUShader(s.device, vs)
	fs := sdl.CreateGPUShader(
		s.device,
		{
			code_size = uint(len(frag)),
			code = raw_data(frag),
			entrypoint = "main",
			format = {.SPIRV},
			stage = .FRAGMENT,
			num_samplers = 2,
		},
	)
	if fs == nil {return nil}
	defer sdl.ReleaseGPUShader(s.device, fs)
	layouts := [?]sdl.GPUVertexBufferDescription {
		{slot = 0, pitch = size_of(GPU_Vertex), input_rate = .VERTEX},
		{slot = 1, pitch = size_of(GPU_Instance), input_rate = .INSTANCE},
	}
	attrs := [?]sdl.GPUVertexAttribute {
		{0, 0, .FLOAT3, u32(offset_of(GPU_Vertex, pos))},
		{1, 0, .FLOAT2, u32(offset_of(GPU_Vertex, uv))},
		{2, 0, .FLOAT3, u32(offset_of(GPU_Vertex, normal))},
		{3, 1, .FLOAT3, 0},
		{4, 1, .FLOAT3, 12},
		{5, 1, .FLOAT3, 24},
		{6, 1, .FLOAT3, 36},
		{7, 1, .FLOAT4, u32(offset_of(GPU_Instance, color))},
	}
	color := [1]sdl.GPUColorTargetDescription{{format = .R8G8B8A8_UNORM}}
	info := sdl.GPUGraphicsPipelineCreateInfo {
		vertex_shader = vs,
		fragment_shader = fs,
		vertex_input_state = {raw_data(layouts[:]), len(layouts), raw_data(attrs[:]), len(attrs)},
		multisample_state = {
			sample_count = s.samples,
			enable_alpha_to_coverage = s.samples != ._1,
		},
		depth_stencil_state = {
			compare_op = .LESS,
			enable_depth_test = true,
			enable_depth_write = true,
		},
		target_info = {
			color_target_descriptions = raw_data(color[:]),
			num_color_targets = 1,
			depth_stencil_format = s.depth_format,
			has_depth_stencil_target = true,
		},
	}
	if shadow {
		info.multisample_state = {}
		info.target_info.color_target_descriptions = nil
		info.target_info.num_color_targets = 0
	}
	return sdl.CreateGPUGraphicsPipeline(s.device, info)
}

vk_targets :: proc(s: ^VK_Scene, f: ^GPU_Frame) -> bool {
	d := s.device
	if s.point == nil {
		s.point = sdl.CreateGPUSampler(d, {max_lod = 16})
		if s.point == nil {return false}
	}
	if s.nearest == nil {
		s.nearest = sdl.CreateGPUSampler(
			d,
			{address_mode_u = .CLAMP_TO_EDGE, address_mode_v = .CLAMP_TO_EDGE},
		)
		if s.nearest == nil {return false}
	}
	if s.sampler == nil {
		s.sampler = sdl.CreateGPUSampler(
			d,
			{min_filter = .LINEAR, mag_filter = .LINEAR, mipmap_mode = .LINEAR, max_lod = 16},
		)
		if s.sampler == nil {return false}
		s.depth_format = .D32_FLOAT
		if !sdl.GPUTextureSupportsFormat(
			d,
			s.depth_format,
			.D2,
			{.DEPTH_STENCIL_TARGET, .SAMPLER},
		) {s.depth_format = .D16_UNORM}
	}
	samples: sdl.GPUSampleCount = ._1
	counts := [2]sdl.GPUSampleCount{._4, ._2}
	// Some Vulkan drivers expose four samples but no two-sample mode.
	if f.samples == 2 {counts = {._2, ._4}}
	for count in counts {
		if f.samples > 1 &&
		   sdl.GPUTextureSupportsSampleCount(d, .R8G8B8A8_UNORM, count) &&
		   sdl.GPUTextureSupportsSampleCount(d, s.depth_format, count) {
			samples = count
			break
		}
	}
	if s.pipeline != nil &&
	   s.shadow_size == f.shadow &&
	   s.samples == samples &&
	   f.width == s.width &&
	   f.height == s.height {return true}
	vk_targets_close(s)
	s.samples, s.width, s.height = samples, f.width, f.height
	info := sdl.GPUTextureCreateInfo {
		type                 = .D2,
		format               = s.depth_format,
		usage                = {.DEPTH_STENCIL_TARGET},
		width                = u32(f.width),
		height               = u32(f.height),
		layer_count_or_depth = 1,
		num_levels           = 1,
		sample_count         = samples,
	}
	s.depth = sdl.CreateGPUTexture(d, info)
	if s.depth == nil {return false}
	if samples != ._1 {
		info.format, info.usage = .R8G8B8A8_UNORM, {.COLOR_TARGET}
		s.multisample = sdl.CreateGPUTexture(d, info)
		if s.multisample == nil {return false}
	}
	s.shadow_size = f.shadow
	if f.shadow > 0 {
		info.format, info.usage = s.depth_format, {.DEPTH_STENCIL_TARGET, .SAMPLER}
		info.width, info.height = u32(f.shadow), u32(f.shadow)
		info.sample_count = ._1
		s.shadow = sdl.CreateGPUTexture(d, info)
		if s.shadow == nil {return false}
		s.shadow_pipeline = vk_pipeline(s, true)
		if s.shadow_pipeline == nil {return false}
	}
	s.pipeline = vk_pipeline(s, false)
	return s.pipeline != nil
}

vk_draw :: proc(
	s: ^VK_Scene,
	cmd: ^sdl.GPUCommandBuffer,
	dst: ^sdl.GPUTexture,
	f: ^GPU_Frame,
) -> bool {
	color := [1]sdl.GPUColorTargetInfo{{texture = dst, load_op = .CLEAR, store_op = .STORE}}
	if s.multisample != nil {
		color[0] = {
			texture         = s.multisample,
			load_op         = .CLEAR,
			store_op        = .RESOLVE,
			resolve_texture = dst,
		}
	}
	depth := sdl.GPUDepthStencilTargetInfo {
		texture          = s.depth,
		clear_depth      = 1,
		load_op          = .CLEAR,
		store_op         = .DONT_CARE,
		stencil_load_op  = .DONT_CARE,
		stencil_store_op = .DONT_CARE,
	}
	pipeline := s.pipeline
	uniforms := f.uniforms
	shadow := s.white
	targets, count := raw_data(color[:]), u32(1)
	if dst == nil {
		targets, count = nil, 0
		pipeline = s.shadow_pipeline
		depth.texture = s.shadow
		depth.store_op = .STORE
		uniforms[7][0] = 1
	} else if s.shadow != nil {
		shadow = s.shadow
	}
	pass := sdl.BeginGPURenderPass(cmd, targets, count, &depth)
	if pass == nil {return false}
	defer sdl.EndGPURenderPass(pass)
	sdl.BindGPUGraphicsPipeline(pass, pipeline)
	sdl.PushGPUVertexUniformData(cmd, 0, &uniforms, size_of(f.uniforms))
	for draw in s.draws {
		bindings := [2]sdl.GPUBufferBinding{{draw.buffer, 0}, {s.instances.buffer, draw.offset}}
		tex := [2]sdl.GPUTextureSamplerBinding{{draw.texture, draw.sampler}, {shadow, s.nearest}}
		sdl.BindGPUVertexBuffers(pass, 0, raw_data(bindings[:]), 2)
		sdl.BindGPUFragmentSamplers(pass, 0, raw_data(tex[:]), 2)
		sdl.DrawGPUPrimitives(pass, draw.vertices, draw.instances, 0, 0)
	}
	return true
}

gpu_vk_render :: proc(r: ^sdl.Renderer, target: ^sdl.Texture, f: ^GPU_Frame) -> bool {
	s := &vk_scene
	if s.device == nil {
		d := cast(^sdl.GPUDevice)sdl.GetPointerProperty(
			sdl.GetRendererProperties(r),
			sdl.PROP_RENDERER_GPU_DEVICE_POINTER,
			nil,
		)
		if d == nil || string(sdl.GetGPUDeviceDriver(d)) != "vulkan" {return false}
		s.device = d
	}
	dst := cast(^sdl.GPUTexture)sdl.GetPointerProperty(
		sdl.GetTextureProperties(target),
		sdl.PROP_TEXTURE_GPU_TEXTURE_POINTER,
		nil,
	)
	if dst == nil || !sdl.FlushRenderer(r) || !vk_targets(s, f) {return false}
	cmd := sdl.AcquireGPUCommandBuffer(s.device)
	if cmd == nil {return false}
	if !vk_upload(s, cmd, f) ||
	   (s.shadow != nil && !vk_draw(s, cmd, nil, f)) ||
	   !vk_draw(s, cmd, dst, f) {
		_ = sdl.CancelGPUCommandBuffer(cmd)
		gpu_vk_close()
		return false
	}
	if !sdl.SubmitGPUCommandBuffer(cmd) {
		gpu_vk_close()
		return false
	}
	return true
}
