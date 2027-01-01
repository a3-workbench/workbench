// SPDX-License-Identifier: MPL-2.0
package terrain

// A cell covers 256 metres. The flat array stores only indices, so it
// preserves the original WRP order and has no per-object allocation.
Blocks :: 120
Block_Size :: WORLD_SIZE / Blocks
Spatial :: struct {
	offsets: []int,
	indices: []i32,
}

destroy_index :: proc(index: ^Spatial) {
	delete(index.offsets)
	delete(index.indices)
	index^ = {}
}

block :: proc(n: f32) -> int {return clamp(int(n) / Block_Size, 0, Blocks - 1)}

build_index :: proc(objects: []Instance) -> Spatial {
	count := Blocks * Blocks
	offsets := make([]int, count + 1)
	indices := make([]i32, len(objects))
	for &obj in objects {
		p := obj.transform[3]
		offsets[block(p.x) + Blocks * block(p.z)] += 1
	}
	for i in 1 ..= count {offsets[i] += offsets[i - 1]}
	for i := len(objects) - 1; i >= 0; i -= 1 {
		p := objects[i].transform[3]
		cell := block(p.x) + Blocks * block(p.z)
		offsets[cell] -= 1
		indices[offsets[cell]] = i32(i)
	}
	return {offsets, indices}
}

nearby :: proc(index: Spatial, x, z, radius: f32) -> []i32 {
	if len(index.offsets) == 0 || radius <= 0 {return nil}
	left, right := block(x - radius), block(x + radius)
	top, bottom := block(z - radius), block(z + radius)
	n := 0
	for row in top ..= bottom {
		base := row * Blocks
		n += index.offsets[base + right + 1] - index.offsets[base + left]
	}
	result := make([]i32, n, context.temp_allocator)
	cursor := 0
	for row in top ..= bottom {
		base := row * Blocks
		start, end := index.offsets[base + left], index.offsets[base + right + 1]
		cursor += copy(result[cursor:], index.indices[start:end])
	}
	return result
}
