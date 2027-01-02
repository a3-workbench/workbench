// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/library"
import "../../core/paa"
import "../../core/terrain"
import "core:fmt"
import "core:math"

Road_Layer :: struct {
	airfield: Airfield,
	data:     terrain.Roads,
	paint:    [64]paa.Image,
}

load_road_layer :: proc(d: ^Terrain_Data) {
	path := d.source.path
	if path == "" && d.path != "" {path = fmt.tprintf("%s/map_altis.pbo", d.path)}
	layer := &d.roads
	index_airfield(d)
	layer.data = terrain.load_roads(path)
	for style, i in layer.data.types {
		if style.texture == "" || style.width <= 0 {continue}
		layer.paint[i], _ = library.read_texture(&d.archive, style.texture, 256)
	}
}

free_roads :: proc(layer: ^Road_Layer) {
	free_airfield(&layer.airfield)
	for img in layer.paint {delete(img.pixels)}
	terrain.destroy_roads(&layer.data)
	layer^ = {}
}

// Paint onto both satellite and close-up tiles. These share the exact depth
// of the terrain triangles at every LOD. Texture phase uses island metres,
// so streaming a neighbouring tile never restarts the centre line.
paint_roads :: proc(
	layer: ^Road_Layer,
	img: paa.Image,
	origin: [2]f64,
	step: f64,
	mask: []u8 = nil,
) {
	if layer == nil || img.width <= 0 || img.width != img.height || step <= 0 {return}
	pave_airfield(&layer.airfield, img, origin, step, mask)
	budget := 16 << 20
	for link in layer.data.links {
		tex := layer.paint[link.kind]
		if tex.width == 0 {continue}
		half := layer.data.types[link.kind].width * 0.5
		a := (link.a - origin) / step
		b := (link.b - origin) / step
		radius := half / step
		if min(a.x, b.x) > f64(img.width) + radius ||
		   max(a.x, b.x) < -radius ||
		   min(a.y, b.y) > f64(img.height) + radius ||
		   max(a.y, b.y) < -radius {continue}
		budget -= road_strip(img, tex, a, b, radius, link.start / step, mask, budget)
		if budget <= 0 {break}
	}
}

@(private)
road_strip :: proc(
	img, tex: paa.Image,
	a, b: [2]f64,
	radius, phase: f64,
	mask: []u8,
	budget: int,
) -> int {
	delta := b - a
	length := math.sqrt(delta.x * delta.x + delta.y * delta.y)
	if length <= 0 {return 0}
	axis := delta / length
	vertical := abs(axis.y) > abs(axis.x)
	i := 1 if vertical else 0
	j := 1 - i
	lo := max(0, int(min(a[i], b[i]) - radius))
	hi := min(img.width - 1, int(max(a[i], b[i]) + radius))
	spent := 0
	for u in lo ..= hi {
		x := f64(u) + 0.5
		center := a[j] + (x - a[i]) * axis[j] / axis[i]
		reach := radius / abs(axis[i])
		start := max(0, int(center - reach))
		end := min(img.width - 1, int(center + reach))
		spent += max(1, end - start + 1)
		if spent > budget {return spent}
		for v in start ..= end {
			p := [2]f64{x, f64(v) + 0.5}
			if vertical {p = {p.y, p.x}}
			offset := p - a
			t := offset.x * axis.x + offset.y * axis.y
			cross := axis.x * offset.y - axis.y * offset.x
			beyond := t - clamp(t, 0, length)
			if cross * cross + beyond * beyond >= radius * radius {continue}
			// Extend the colour through the joint without wrapping the outside edge.
			s := clamp(0.5 + cross / (radius * 2), 0, 0.999999)
			w := (phase + t) / (radius * 2) * f64(tex.width) / f64(tex.height)
			row := min(tex.height - 1, int((w - math.floor(w)) * f64(tex.height)))
			src := (row * tex.width + int(s * f64(tex.width))) * 4
			dst := (img.height - 1 - int(p.y)) * img.width + int(p.x)
			alpha := int(tex.pixels[src + 3])
			if alpha == 0 {continue}
			for k in 0 ..< 3 {
				img.pixels[4 * dst + k] = u8(
					(int(img.pixels[4 * dst + k]) * (255 - alpha) +
						int(tex.pixels[src + k]) * alpha +
						127) /
					255,
				)
			}
			img.pixels[4 * dst + 3] = max(img.pixels[4 * dst + 3], u8(alpha))
			if len(mask) > 0 && alpha >= 96 {mask[dst] = 1}
		}
	}
	return spent
}

road_at :: proc(s: ^Scenery, p: [2]f64) -> bool {
	g := &s.gpu.ground
	if len(g.paved) == 0 {return false}
	uv := (p - g.detail) / 96
	if uv.x < 0 || uv.x >= 1 || uv.y < 0 || uv.y >= 1 {return false}
	n := g.close.width
	return g.paved[(n - 1 - int(uv.y * f64(n))) * n + int(uv.x * f64(n))] != 0
}
