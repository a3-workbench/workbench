// SPDX-License-Identifier: MPL-2.0
package face

import "../paa"
import "../texture"
import "core:image"
import "core:image/jpeg"
import "core:image/png"

Side :: 512
Bytes :: Side * Side * 4
History :: 12
Layer :: struct {
	pixels:        []u8,
	stack:         [History][]u8,
	cursor, count: int,
}

init :: proc() -> Layer {
	return {pixels = make([]u8, Bytes)}
}

destroy :: proc(layer: ^Layer) {
	delete(layer.pixels)
	for entry in layer.stack {delete(entry)}
	layer^ = {}
}

// Each history entry owns the layer before one brush stroke. Swap buffers
// during undo and redo, reusing the same bounded storage.
remember :: proc(layer: ^Layer) {
	if layer.cursor == History {
		first := layer.stack[0]
		for i in 1 ..< History {layer.stack[i - 1] = layer.stack[i]}
		layer.stack[History - 1] = first
		layer.cursor -= 1
	}
	i := layer.cursor
	if layer.stack[i] == nil {layer.stack[i] = make([]u8, Bytes)}
	copy(layer.stack[i], layer.pixels)
	layer.cursor += 1
	layer.count = layer.cursor
}

step :: proc(layer: ^Layer, redo: bool) -> bool {
	if redo && layer.cursor == layer.count || !redo && layer.cursor == 0 {return false}
	if !redo {layer.cursor -= 1}
	i := layer.cursor
	layer.stack[i], layer.pixels = layer.pixels, layer.stack[i]
	if redo {layer.cursor += 1}
	return true
}

stamp :: proc(layer: ^Layer, pos: [2]int, radius: int, color: [4]u8) {
	for y in max(0, pos.y - radius) ..= min(Side - 1, pos.y + radius) {
		for x in max(0, pos.x - radius) ..= min(Side - 1, pos.x + radius) {
			dx, dy := x - pos.x, y - pos.y
			if dx * dx + dy * dy > radius * radius {continue}
			i := (y * Side + x) * 4
			for value, c in color {layer.pixels[i + c] = value}
		}
	}
}

stroke :: proc(layer: ^Layer, a, b: [2]int, radius: int, color: [4]u8, mirror: bool) {
	for p in ([2][2]int{a, b}) {
		if min(p.x, p.y) < 0 || max(p.x, p.y) >= Side {return}
	}
	if radius < 1 || radius > 64 || len(layer.pixels) != Bytes {return}
	delta := b - a
	n := max(1, max(abs(delta.x), abs(delta.y)) / max(1, radius / 3))
	for i in 0 ..= n {
		p := a + delta * i / n
		stamp(layer, p, radius, color)
		if mirror {stamp(layer, {Side - 1 - p.x, p.y}, radius, color)}
	}
}

// Only caller-supplied artwork can be composited into an export. Installed
// reference textures remain in the viewport, separate from the paint layer.
encode :: proc(layer: ^Layer, custom: paa.Image, jpg: bool) -> ([dynamic]u8, bool) {
	if len(layer.pixels) != Bytes || jpg && len(custom.pixels) == 0 {return nil, false}
	img := image.Image {
		width    = Side,
		height   = Side,
		channels = 4,
		depth    = 8,
		pixels   = make([dynamic]u8, Bytes),
	}
	defer delete(img.pixels)
	if len(custom.pixels) == 0 {
		copy(img.pixels[:], layer.pixels)
	} else {
		if custom.width != Side ||
		   custom.height != Side ||
		   len(custom.pixels) != Bytes {return nil, false}
		for i := 0; i < Bytes; i += 4 {
			alpha := int(layer.pixels[i + 3])
			for c in 0 ..< 3 {
				img.pixels[i + c] = u8(
					(int(layer.pixels[i + c]) * alpha +
						int(custom.pixels[i + c]) * (255 - alpha) +
						127) /
					255,
				)
			}
			img.pixels[i + 3] = 255
		}
	}
	out: [dynamic]u8
	ok := false
	if jpg {ok = jpeg.save_to_buffer(&out, &img, quality = 88) == nil} else {ok = png.save_to_buffer(&out, &img) == nil}
	if !ok {delete(out); return nil, false}
	return out, true
}

resize :: proc(src: paa.Image) -> (paa.Image, bool) {
	if src.width != src.height {return {}, false}
	img, ok := texture.edit(src, {width = Side, height = Side, alpha = u8(255)})
	if !ok {return {}, false}
	defer delete(img.pixels)
	pixels := make([]u8, Bytes)
	copy(pixels, img.pixels[:])
	return {Side, Side, pixels}, true
}

// Header validation happens before pixel allocation for dropped JPEGs.
load_jpeg :: proc(data: []u8) -> (paa.Image, bool) {
	header, err := jpeg.load_from_bytes(data, {.do_not_decompress_image})
	if err != nil {return {}, false}
	defer jpeg.destroy(header)
	w := header.width
	if header.height != w || !texture.valid_size(w, w) {return {}, false}
	img, invalid := jpeg.load_from_bytes(data, {.alpha_add_if_missing})
	if invalid != nil {return {}, false}
	defer jpeg.destroy(img)
	if img.width != w ||
	   img.height != w ||
	   img.channels != 4 ||
	   len(img.pixels) != w * w * 4 {return {}, false}
	pixels := make([]u8, w * w * 4)
	copy(pixels, img.pixels[:])
	return {w, w, pixels}, true
}
