// SPDX-License-Identifier: MPL-2.0
package odol

import "../mesh"
import "core:strings"

// Static ODOL 73 resolution LODs. All offsets are little endian. Never
// resolve embedded paths or assume that animation and material data are safe.
// https://community.bistudio.com/wiki/P3D_File_Format_-_ODOLV4x
Max_Vertices :: 150000
Max_Faces :: 200000
Max_LOD :: 32 << 20

word :: proc(data: []u8, at: int) -> int {
	return(
		int(data[at]) |
		int(data[at + 1]) << 8 |
		int(data[at + 2]) << 16 |
		int(data[at + 3]) << 24 \
	)
}

scalar :: proc(data: []u8, at: int) -> f32 {
	return transmute(f32)u32(word(data, at))
}

vector :: proc(data: []u8, at: int) -> mesh.Point {
	return {scalar(data, at), scalar(data, at + 4), scalar(data, at + 8)}
}

finite :: proc(p: mesh.Point) -> bool {
	return abs(p.x) <= 100000 && abs(p.y) <= 100000 && abs(p.z) <= 100000
}

// The start and end arrays follow variable-length skeleton and animation
// metadata. Match the complete contiguous set, independent of physical order.
directory :: proc(data: []u8, start, count: int) -> int {
	end := min(start + (2 << 20), len(data) - count * 9)
	budget := 256
	for i in start ..< end {
		first, last := word(data, i), word(data, i + count * 4)
		if first < i + count * 9 ||
		   last <= first ||
		   last > len(data) ||
		   last - first > Max_LOD {continue}
		// Logical LOD order can differ from physical storage order. Reject
		// overlapping candidates cheaply, then validate the entire partition.
		if count > 1 {
			a, b := word(data, i + 4), word(data, i + count * 4 + 4)
			if a < i + count * 9 || b <= a || b > len(data) || (a < last && b > first) {continue}
		}
		budget -= 1
		if budget < 0 {return -1}
		lo, hi, total := first, last, 0
		valid := true
		for j in 0 ..< count {
			a, b := word(data, i + j * 4), word(data, i + (count + j) * 4)
			if a < i + count * 9 ||
			   b <= a ||
			   b > len(data) ||
			   data[i + count * 8 + j] > 1 {valid = false; break}
			for k in 0 ..< j {
				if a < word(data, i + (count + k) * 4) &&
				   b > word(data, i + k * 4) {valid = false; break}
			}
			if !valid {break}
			lo, hi, total = min(lo, a), max(hi, b), total + b - a
		}
		if valid && hi - lo == total {return i}
	}
	return -1
}

visual :: proc(
	data: []u8,
	coarse := false,
	finer := 0,
) -> (
	lod: []u8,
	center: mesh.Point,
	ok: bool,
) {
	if len(data) < 192 ||
	   len(data) > 128 << 20 ||
	   string(data[:4]) != "ODOL" ||
	   word(data, 4) != 73 {return}
	end := strings.index_byte(string(data[12:min(len(data), 4096)]), 0)
	if end < 0 || 17 + end > len(data) {return}
	count := word(data, 13 + end)
	if count < 2 || count > 128 {return}
	resolutions := 17 + end
	info := resolutions + count * 4
	if info + 176 > len(data) {return}
	res := scalar(data, resolutions)
	if !(res >= 0 && res < 10000) {return}
	center = vector(data, info + 104)
	if !finite(center) {return}
	i := directory(data, info + 176, count)
	if i < 0 {return}
	if coarse {
		first := i
		for j in 1 ..< count {
			r := scalar(data, resolutions + j * 4)
			if !(r > res && r < 1000) {break}
			i += 4
			res = r
		}
		i -= clamp(finer, 0, (i - first) / 4) * 4
	}
	return data[word(data, i):word(data, i + count * 4)], center, true
}

vertex_count :: proc(lod: []u8) -> (n, start: int) {
	if len(lod) < 80 {return}
	proxies := word(lod, 0)
	if proxies > 4096 {return}
	i := 4
	for _ in 0 ..< proxies {
		if i >= len(lod) {return}
		size := strings.index_byte(string(lod[i:min(i + 4096, len(lod))]), 0)
		if size < 0 {return}
		i += size + 65
	}
	if i + 4 > len(lod) {return}
	i += 4 + word(lod, i) * 4
	if i + 4 > len(lod) {return}
	bones := word(lod, i)
	if bones > 4096 {return}
	i += 4
	for _ in 0 ..< bones {
		if i + 4 > len(lod) {return}
		i += 4 + word(lod, i) * 4
	}
	if i + 60 > len(lod) {return}
	return word(lod, i), i + 60
}

// Caller owns the mesh. Preserve the model's X/right, Y/up, Z/forward axes,
// metre scale and original face order. No normalisation for world placement.
parse :: proc(
	data: []u8,
	materials: ^Materials = nil,
	compact := false,
) -> (
	m: mesh.Mesh,
	ok: bool,
) {
	// Mission objects need the original model origin even for distant LODs.
	lod, center, valid := visual(data, compact, 1)
	if !valid {return}
	return decode(lod, center, materials)
}

// WRP transforms already place the model's bounding centre in world space.
// Retain centred coordinates when switching between resolution LODs.
scenery :: proc(
	data: []u8,
	finer := 0,
	materials: ^Materials = nil,
	finest := false,
) -> (
	mesh.Mesh,
	bool,
) {
	lod, _, valid := visual(data, !finest, finer)
	if !valid {return {}, false}
	return decode(lod, {}, materials)
}

decode :: proc(lod: []u8, center: mesh.Point, materials: ^Materials) -> (m: mesh.Mesh, ok: bool) {
	valid := len(lod) <= Max_LOD
	if !valid {return}
	n, start := vertex_count(lod)
	if n < 3 || n > Max_Vertices {return}
	// The last byte is the per-LOD terminator. The size excludes the
	// size word itself and must be followed by the point flag count.
	for i in start ..< len(lod) - 36 {
		if word(lod, i) != len(lod) - 5 - i || word(lod, i + 4) != n {continue}
		if vertices(&m, lod[i + 4:len(lod) - 1], n, center, materials) &&
		   polygons(&m, lod[start - 4:i], n, materials) {
			return m, true
		}
		if materials != nil {destroy_materials(materials)}
		mesh.destroy(&m)
		return
	}
	return
}

// Character uniforms use a separate head mesh. Check the proxy table, since
// class prefixes alone also match equipment and other non-body models.
head_proxy :: proc(data: []u8) -> bool {
	lod, _, ok := visual(data)
	if !ok || len(lod) < 4 {return false}
	count := word(lod, 0)
	if count > 4096 {return false}
	i := 4
	for _ in 0 ..< count {
		if i >= len(lod) {return false}
		n := strings.index_byte(string(lod[i:min(i + 4096, len(lod))]), 0)
		if n < 0 || i + n + 65 > len(lod) {return false}
		if strings.equal_fold(
			string(lod[i:i + n]),
			"\\a3\\characters_f\\proxies\\head_male",
		) {return true}
		i += n + 65
	}
	return false
}
