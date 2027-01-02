// SPDX-License-Identifier: MPL-2.0
package main

import "core:strings"

// Cut just one instance, including its shadow and picking mesh. Moving the
// plane never edits the model file, the mission or neighbouring instances.
toggle_section :: proc(v: ^Preview, a: Region) {
	cam := &desk.camera
	if cam.section != 0 {cam.section = 0; v.status = "Cutaway closed."; return}
	if !scenery.gpu.active {v.status = "Building cutaways require Vulkan or OpenGL."; return}
	id := screen_object(a)
	p: [3]f32
	if id & Mission_Bit != 0 {
		i := int(id &~ Mission_Bit)
		if i >= len(v.scene.points) ||
		   !strings.has_prefix(v.scene.points[i].object_type, "Land_") {
			v.status = "Point at a building to open a cutaway."
			return
		}
		pos := v.scene.points[i].position
		p = {f32(pos.x), f32(pos.y), f32(pos.z)}
	} else {
		world := &scenery.data.world
		if id == 0 ||
		   int(id) >
			   len(world.objects) {v.status = "Point at a building to open a cutaway."; return}
		obj := world.objects[id - 1]
		path := world.models[obj.model]
		if !building_detail(path, 0, 1) && !strings.contains(path, "structures") {
			v.status = "Point at a building to open a cutaway."
			return
		}
		p = obj.position
	}
	h, ok := on_ground(f64(p.x), f64(p.z))
	if !ok {return}
	if id & Mission_Bit != 0 {h = max(h, f64(p.y))}
	cam.section = id
	cam.ceiling = f32(h) + 2.25
	v.status = "Cutaway open. Hold Ctrl and scroll to change floors."
}
