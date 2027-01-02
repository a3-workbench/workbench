// SPDX-License-Identifier: MPL-2.0
package odol

import "../mesh"
import "core:strings"

// Resolve single-vertex selections in a small ODOL 73 Memory LOD. Composite
// ship anchors have no visual faces, so never pass these through polygons.
memory_points :: proc(data: []u8, names: []string, points: []mesh.Point) -> bool {
	if len(names) != len(points) || len(names) > 64 || len(data) > 1 << 20 {return false}
	_, center, ok := visual(data)
	if !ok {return false}
	end := strings.index_byte(string(data[12:min(len(data), 4096)]), 0)
	n := word(data, 13 + end)
	start := 17 + end
	dir := directory(data, start + n * 4 + 176, n)
	if dir < 0 {return false}
	for i in 0 ..< n {
		if scalar(data, start + i * 4) != f32(1e15) {continue}
		lod := data[word(data, dir + 4 * i):word(data, dir + 4 * (i + n))]
		count, at := vertex_count(lod)
		if count < 1 || count > 4096 {return false}
		for j in at ..< len(lod) - 36 {
			if word(lod, j) != len(lod) - j - 5 || word(lod, j + 4) != count {continue}
			m: mesh.Mesh
			defer mesh.destroy(&m)
			if !vertices(&m, lod[j + 4:len(lod) - 1], count, center, nil) {return false}
			for name, k in names {
				if len(name) > 64 || len(name) == 0 {return false}
				loc := strings.index(string(lod[at:j]), name)
				if loc < 0 {return false}
				p := at + loc + len(name)
				if p + 27 > j ||
				   lod[p] != 0 ||
				   word(lod, p + 14) != 1 ||
				   lod[p + 18] != 0 {return false}
				slot := word(lod, p + 19)
				if slot >= count {return false}
				points[k] = m.vertices[slot]
			}
			return true
		}
	}
	return false
}
