// SPDX-License-Identifier: MPL-2.0
package main

import "core:math"
import "core:sync"

// Slot zero stores faces without a usable diffuse texture. Other slots
// correspond to the immutable PAA images borrowed by the shape.
GPU_Mesh :: struct {
	low, high:        [3]f32,
	vertices:         []GPU_Vertex,
	ends:             [33]int,
	tinted, textured: [dynamic]GPU_Instance,
	ids:              [dynamic]u32,
	used:             bool,
}

GPU_Batch :: struct {
	section:          u32,
	ceiling:          f32,
	pick:             GPU_Hit,
	collecting:       bool,
	active, previous: [dynamic]^Shape,
	draws:            [dynamic]GPU_Draw,
}

// Reusing a shape cache slot after eviction must never reuse a GPU key.
gpu_mesh_key: u64 = 101

gpu_free_mesh :: proc(shape: ^Shape) {
	g := shape.gpu_mesh
	if g == nil {return}
	delete(g.vertices)
	delete(g.tinted)
	delete(g.ids)
	delete(g.textured)
	free(g)
	shape.gpu_mesh = nil
}

gpu_free_batch :: proc(b: ^GPU_Batch) {
	delete(b.active)
	delete(b.previous)
	delete(b.draws)
	b^ = {}
}

gpu_material :: proc(shape: ^Shape, i: int) -> int {
	if i >= len(shape.materials.faces) {return 0}
	slot := shape.materials.faces[i]
	if slot < 0 ||
	   slot >= min(32, len(shape.textures)) ||
	   shape.textures[slot].width <= 0 {return 0}
	return slot + 1
}

gpu_normal :: proc(u, v: [3]f32) -> [3]f32 {
	n := [3]f32{u.y * v.z - u.z * v.y, u.z * v.x - u.x * v.z, u.x * v.y - u.y * v.x}
	n2 := n.x * n.x + n.y * n.y + n.z * n.z
	if !(n2 > 1e-12) {return {0, 1, 0}}
	return n / math.sqrt(n2)
}

// Count faces before expanding them, so all materials share one allocation.
// Keep flat normals on duplicated corners, particularly on buildings.
gpu_prepare_mesh :: proc(shape: ^Shape) -> ^GPU_Mesh {
	g := new(GPU_Mesh)
	shape.gpu_mesh = g
	m := &shape.geometry
	// Preserve uploaded geometry across temporary culling. A shape reset
	// clears its key, even when the same slot is reused for another LOD.
	if shape.gpu_key == 0 {shape.gpu_key = sync.atomic_add(&gpu_mesh_key, u64(len(g.ends)))}
	if len(m.vertices) > 0 {
		g.low, g.high = m.vertices[0], m.vertices[0]
		for v in m.vertices {
			for value, i in v {
				g.low[i] = min(g.low[i], value)
				g.high[i] = max(g.high[i], value)
			}
		}
	}
	g.vertices = make([]GPU_Vertex, len(m.faces) * 3)
	for _, i in m.faces {g.ends[gpu_material(shape, i)] += 3}
	start := 0
	for &end in g.ends {
		count := end
		end = start
		start += count
	}
	for face, i in m.faces {
		slot := gpu_material(shape, i)
		p := m.vertices[face[0]]
		n := gpu_normal(m.vertices[face[1]] - p, m.vertices[face[2]] - p)
		for index in face {
			v := &g.vertices[g.ends[slot]]
			v.pos = m.vertices[index]
			v.normal = n
			if slot != 0 {v.uv = shape.materials.uv[index]}
			g.ends[slot] += 1
		}
	}
	return g
}

gpu_instance :: proc(b: ^GPU_Batch, shape: ^Shape, pose: Placement, id: u32) {
	g := shape.gpu_mesh
	if g == nil {g = gpu_prepare_mesh(shape)}
	if !g.used {
		append(&b.active, shape)
		g.used = true
		clear(&g.textured)
		clear(&g.tinted)
		clear(&g.ids)
	}
	append(&g.ids, id)
	mode := f32(2) if b.section != 0 && b.section == id else f32(1)
	if g.ends[0] > 0 {
		c := shape.color
		tint := [4]f32{f32(c.r) / 255, f32(c.g) / 255, f32(c.b) / 255, mode}
		append(&g.tinted, GPU_Instance{pose, tint})
	}
	if g.ends[0] < len(g.vertices) {
		append(&g.textured, GPU_Instance{pose, {1, 1, 1, mode}})
	}
}

gpu_finish_batch :: proc(b: ^GPU_Batch) -> []GPU_Draw {
	// Shape slots stay fixed for the lifetime of a world. A slot may
	// already have been evicted and repopulated while loading this frame.
	for shape in b.previous {
		if shape.gpu_mesh != nil && !shape.gpu_mesh.used {gpu_free_mesh(shape)}
	}
	clear(&b.draws)
	b.pick = {}
	for shape in b.active {
		g := shape.gpu_mesh
		g.used = false
		start := 0
		for end, i in g.ends {
			if end == start {continue}
			draw := GPU_Draw {
				key       = shape.gpu_key + u64(i),
				vertices  = g.vertices[start:end],
				instances = g.tinted[:],
			}
			if i != 0 {
				draw.image = shape.textures[i - 1]
				draw.instances = g.textured[:]
			}
			append(&b.draws, draw)
			start = end
		}
	}
	b.previous, b.active = b.active, b.previous
	clear(&b.active)
	return b.draws[:]
}

// Borrowed slices remain valid until the next scene update. The normal
// visibility pass pins visible shapes by marking them with s.stamp.
gpu_collect :: proc(s: ^Scenery, c: ^Relief_Camera, cover: bool) -> []GPU_Draw {
	b := &s.gpu_batch
	b.section, b.ceiling = s.camera.section, s.camera.ceiling
	if s.gpu.lens.id != 0 {b.section, b.ceiling = s.gpu.lens.id, s.gpu.lens.ceiling}
	b.collecting = true
	defer b.collecting = false
	s.drawn, s.faces = 0, 0
	remaining := s.canvas.remaining
	defer s.canvas.remaining = remaining
	s.canvas.remaining = 0
	draw_placements(s, c)
	draw_world(s, c)
	if grass_enabled && !underwater_view && c.radius < 60 && cover {draw_grass(s, c)}
	return gpu_finish_batch(b)
}
