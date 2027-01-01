// SPDX-License-Identifier: MPL-2.0
package mesh

import "core:testing"

quad :: "v 0 0 0\r\nv 2 0 0\nv 2 1 0\nv 0 1 0\n"

@(test)
relative_and_absolute :: proc(t: ^testing.T) {
	m, ok := parse(quad + "f -4//1 -3/2/1 3 4 # polygon")
	defer destroy(&m)
	testing.expect(t, ok && len(m.faces) == 2)
	if !ok || len(m.faces) != 2 {return}
	testing.expect(t, m.faces[1] == [3]int{0, 2, 3})
	testing.expect(t, m.size == Point{2, 1, 0} && m.vertices[0] == Point{-0.5, -0.25, 0})
}

@(test)
invalid_data :: proc(t: ^testing.T) {
	for src in ([]string{quad, quad + "f 1 0 3", quad + "f -5 1 2", quad + "f 1 2 5", quad + "f 1 2", quad + "v 1 nan 3\nf 1 2 3", quad + "f 1 2 3a"}) {
		m, ok := parse(src)
		destroy(&m)
		testing.expect(t, !ok)
	}
}

@(test)
occlusion :: proc(t: ^testing.T) {
	m, ok := parse(quad + "v 0 0 .1\nv 2 0 .1\nv 2 1 .3\nf 1 2 3\nf 5 6 7")
	defer destroy(&m)
	if !ok {testing.expect(t, false); return}
	a, b: [4096]Pixel
	testing.expect(t, render(m, {zoom = 1}, 64, 64, a[:]))
	m.faces[0], m.faces[1] = m.faces[1], m.faces[0]
	testing.expect(t, render(m, {zoom = 1}, 64, 64, b[:]))
	testing.expect(t, a == b && a[37 * 64 + 42] != a[0])
}
