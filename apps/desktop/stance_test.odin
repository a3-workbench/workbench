// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/mesh"
import "../../core/mission"
import "core:testing"

@(test)
stance_control :: proc(t: ^testing.T) {
	a := Attribute_Panel {
		fields    = []mission.Attribute{{"Attributes/unitPos", "auto", false}},
		searching = true,
	}
	defer delete(a.results)
	defer delete(a.search.data)
	defer delete(a.editor.data)
	attribute_edit(&a, "stance")
	testing.expect(t, len(a.results) == 1)
	a.searching = false
	attribute_key(nil, &a, {scancode = .LEFT}, 4)
	testing.expect(t, string(a.editor.data[:]) == "down")
	attribute_edit(&a, "junk")
	attribute_key(nil, &a, {scancode = .LEFT}, 4)
	testing.expect(t, string(a.editor.data[:]) == "middle")
	attribute_key(nil, &a, {scancode = .ESCAPE}, 4)
	testing.expect(t, a.searching && !attribute_modified(&a))
}

@(test)
stance_preview :: proc(t: ^testing.T) {
	shape := Shape {
		foot = -0.9,
		body = true,
	}
	defer mesh.destroy(&shape.geometry)
	append(
		&shape.geometry.vertices,
		mesh.Point{0, -0.9, 0},
		mesh.Point{0, -0.41, 0},
		mesh.Point{0, 0.6, 0},
	)
	pose := placement_pose({})
	prone := body_pose(pose, &shape, .Prone)
	testing.expect(
		t,
		sensible_basis(prone) && prone[1].z == 1 && prone[2].y == 1 && prone[3].y < 0.25,
	)
	testing.expect(t, sensible_basis(head_pose(prone, &shape, .Prone)))
	crouch_uniform(&shape, &shape.geometry)
	v := shape.geometry.vertices
	testing.expect(t, v[0].y == shape.foot && v[1].z < -0.2 && v[2].y < 0.2)
}
