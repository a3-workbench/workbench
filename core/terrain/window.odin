// SPDX-License-Identifier: MPL-2.0
package terrain

import "../paa"
import "core:math"
import "core:os"
import "core:strings"

// Reuse the overview's validated index. Only the tiles intersecting the
// current camera window need their high resolution mip decoded.
Window_Source :: struct {
	paths:  []string,
	set:    Satellite_Set,
	layout: Mosaic,
	metres: f64,
}

destroy_window :: proc(w: ^Window_Source) {
	for path in w.paths {delete(path)}
	delete(w.paths)
	delete(w.set.tiles)
	w^ = {}
}

@(private)
retain_window :: proc(w: ^Window_Source, paths: []string, set: ^Satellite_Set, size: f64) {
	pad := int(math.round(set.uv.inset * f64(set.side)))
	cell := set.side - 2 * pad
	width := int(math.round(set.uv.scale * size * f64(set.side)))
	if cell < 128 || width < 1 {return}
	w.layout = {0, pad, cell, width}
	w.metres = size / f64(width)
	w.paths = make([]string, len(paths))
	for path, i in paths {w.paths[i] = strings.clone(path)}
	w.set = set^
	set.tiles = nil
}

window_bounds :: proc(
	w: ^Window_Source,
	center: [2]f64,
) -> (
	key: [2]int,
	side: int,
	origin: [2]f64,
) {
	if w.metres <= 0 {return}
	width := w.layout.width
	side = min(1280, width)
	point := center / w.metres
	for value, i in point {
		if !(value >= 0 && value <= f64(width) + 0.01) {return {}, 0, {}}
		key[i] = clamp(int(value / 320 + 0.5) * 320 - side / 2, 0, width - side)
		origin[i] = f64(key[i]) * w.metres
	}
	return
}

window_image :: proc(w: ^Window_Source, key: [2]int, side: int) -> (paa.Image, bool) {
	m := w.layout
	if side <= 0 || side > 1280 || m.cell < 128 || len(w.paths) > 20 {return {}, false}
	for axis in key {if axis < 0 || axis > m.width - side {return {}, false}}
	out := new_ocean(side)
	files: [20]^os.File
	defer {for file in files {if file != nil {os.close(file)}}}
	for tile in w.set.tiles {
		x := tile.x * m.cell - key.x
		y := tile.y * m.cell - (m.width - side - key.y)
		if x >= side || y >= side || x + m.cell <= 0 || y + m.cell <= 0 {continue}
		id := tile.archive
		if files[id] == nil {
			file, err := os.open(w.paths[id])
			if err != nil {delete(out.pixels); return {}, false}
			files[id] = file
		}
		img, err := read_mip(files[id], tile.record, 0, w.set.side)
		if err != "" {delete(out.pixels); return {}, false}
		copy_window(out, img, m, x, y)
		delete(img.pixels)
	}
	return out, true
}

@(private)
copy_window :: proc(out, img: paa.Image, m: Mosaic, x, y: int) {
	start, stop := max(0, -x), min(m.cell, out.width - x)
	for row in max(0, -y) ..< min(m.cell, out.height - y) {
		dst := ((row + y) * out.width + x + start) * 4
		if img.width == 4 {
			for col in start ..< stop {
				src := ((row % 4) * 4 + col % 4) * 4
				copy(out.pixels[dst:][:4], img.pixels[src:][:4])
				dst += 4
			}
		} else {
			src := ((row + m.pad) * img.width + m.pad + start) * 4
			n := (stop - start) * 4
			copy(out.pixels[dst:][:n], img.pixels[src:][:n])
		}
	}
}
