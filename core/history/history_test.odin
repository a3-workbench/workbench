// SPDX-License-Identifier: MPL-2.0
package history

import "../mission"
import "core:testing"

@(test)
branch_after_save :: proc(t: ^testing.T) {
	h: History
	defer destroy(&h)
	points := make([dynamic]mission.Entity, 2)
	defer delete(points)
	remember(&h, {1, {2, 1, 3}, {4, 1, 3}})
	h.saved = h.cursor
	testing.expect(t, step(&h, &points, false) == 1)
	testing.expect(t, points[1].position == [3]f64{2, 1, 3} && dirty(h))
	testing.expect(t, step(&h, &points, true) == 1 && !dirty(h))
	testing.expect(t, points[1].position == [3]f64{4, 1, 3})
	step(&h, &points, false)
	remember(&h, {1, {2, 1, 3}, {2, 1, 3}})
	testing.expect(t, len(h.changes) == 1)
	remember(&h, {1, {2, 1, 3}, {2, 1, 8}})
	testing.expect(t, dirty(h) && step(&h, &points, true) == -2)
}

@(test)
bounded_undo :: proc(t: ^testing.T) {
	h: History
	defer destroy(&h)
	points := make([dynamic]mission.Entity, 1)
	defer delete(points)
	for i in 0 ..< 300 {
		remember(&h, {0, {f64(i), 0, 1}, {f64(i + 1), 0, 1}})
	}
	for _ in 0 ..< 256 {testing.expect(t, step(&h, &points, false) == 0)}
	testing.expect(t, step(&h, &points, false) == -2 && dirty(h))
	testing.expect(t, points[0].position.x == 44)
}

@(test)
placement_and_deletion :: proc(t: ^testing.T) {
	h: History
	defer destroy(&h)
	points: [dynamic]mission.Entity
	defer delete(points)
	add(&h, &points, {id = 8})
	add(&h, &points, {id = 11})
	remove(&h, &points, 0)
	testing.expect(t, len(points) == 1 && points[0].id == 11)
	testing.expect(t, step(&h, &points, false) == 0)
	testing.expect(t, len(points) == 2 && points[0].id == 8 && points[1].id == 11)
	testing.expect(t, step(&h, &points, false) == -1)
	testing.expect(t, step(&h, &points, true) == 1)
	testing.expect(t, step(&h, &points, true) == -1 && points[0].id == 11)
}
