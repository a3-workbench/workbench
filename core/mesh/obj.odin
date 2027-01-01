// SPDX-License-Identifier: MPL-2.0
package mesh

import "core:strconv"
import "core:strings"

Point :: [3]f32
Mesh :: struct {
	vertices: [dynamic]Point,
	faces:    [dynamic][3]int,
	size:     Point,
}

destroy :: proc(m: ^Mesh) {
	delete(m.vertices)
	delete(m.faces)
	m^ = {}
}

word :: proc(s: ^string) -> string {
	for len(s^) > 0 && s^[0] <= ' ' {s^ = s^[1:]}
	n := 0
	for n < len(s^) && s^[n] > ' ' && s^[n] != '#' {n += 1}
	w := s^[:n]
	s^ = s^[n:]
	return w
}

vertex :: proc(m: ^Mesh, rest: string) -> bool {
	line := rest
	p: Point
	for i in 0 ..< 3 {
		token := word(&line)
		if len(token) == 0 || len(token) > 64 {return false}
		n: int
		x, ok := strconv.parse_f64(token, &n)
		if !ok || n != len(token) || !(abs(x) <= 1e10) {return false}
		p[i] = f32(x)
	}
	if len(m.vertices) >= 500000 {return false}
	append(&m.vertices, p)
	return true
}

// Fan triangulation for convex polygons. OBJ relative references are
// resolved against the vertex count at the face declaration.
face :: proc(m: ^Mesh, rest: string) -> bool {
	line := rest
	first, last, count := 0, 0, 0
	for {
		token := word(&line)
		if token == "" {break}
		if slash := strings.index_byte(token, '/'); slash >= 0 {token = token[:slash]}
		if len(token) == 0 || len(token) > 9 {return false}
		n: int
		i, ok := strconv.parse_int(token, 10, &n)
		if !ok || n != len(token) || i == 0 {return false}
		i = i - 1 if i > 0 else len(m.vertices) + i
		if i < 0 || i >= len(m.vertices) {return false}
		if count == 0 {first = i}
		if count >= 2 {
			if len(m.faces) >= 500000 {return false}
			append(&m.faces, [3]int{first, last, i})
		}
		last = i
		count += 1
	}
	return count >= 3
}

parse :: proc(source: string) -> (m: Mesh, ok: bool) {
	ok = parse_into(&m, source)
	if !ok {destroy(&m)}
	return
}

parse_into :: proc(m: ^Mesh, source: string) -> (ok: bool) {
	text := source
	for len(text) > 0 {
		n := strings.index_byte(text, '\n')
		if n < 0 {n = len(text)}
		line := text[:n]
		text = text[min(n + 1, len(text)):]
		switch word(&line) {
		case "v":
			if !vertex(m, line) {return}
		case "f":
			if !face(m, line) {return}
		}
	}
	return fit_preview(m)
}

// Apply only to a preview copy. Retain unscaled dimensions for the inspector.
fit_preview :: proc(m: ^Mesh) -> bool {
	if len(m.faces) == 0 || len(m.vertices) < 3 {return false}
	lo, hi := m.vertices[0], m.vertices[0]
	for p in m.vertices {
		for i in 0 ..< 3 {
			if !(abs(p[i]) <= 1e10) {return false}
			lo[i] = min(lo[i], p[i])
			hi[i] = max(hi[i], p[i])
		}
	}
	m.size = hi - lo
	span := max(m.size.x, m.size.y, m.size.z)
	if span < 1e-12 {return false}
	for &p in m.vertices {p = (p - (lo + hi) * 0.5) / span}
	return true
}
