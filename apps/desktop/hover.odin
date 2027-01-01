// SPDX-License-Identifier: MPL-2.0
package main

import "core:fmt"
import "core:strings"
import sdl "vendor:sdl3"

hovered: int

hover_tip :: proc(r: ^sdl.Renderer, v: ^Preview, a: Region) {
	if sculpt.active ||
	   script_open() ||
	   a.h < 170 ||
	   attributes_open() ||
	   project_form.active ||
	   environment_open ||
	   route_editor.active ||
	   !inside(a) ||
	   desk.welcome ||
	   desk.settings ||
	   desk.menu != 0 ||
	   desk.typing != .None ||
	   desk.placing > 0 ||
	   desk.camera.orbit ||
	   desk.camera.pan ||
	   v.scene.dragging ||
	   v.scene.pan {return}
	for b in desk.buttons[:desk.count] {if inside(b.box) {return}}
	id := screen_object(camera_area(a))
	index := hovered - 1
	if index < 0 && id & Mission_Bit != 0 {index = int(id &~ Mission_Bit)}
	title, sub, code := "", "", ""
	if index >= 0 && index < len(v.scene.points) {
		point := v.scene.points[index]
		title = entity_name(point)
		sub = fmt.tprintf("%s    ID %d", role_name(point), point.id)
		if point.kind == "Object" {code = point.object_type}
	} else if id != 0 && int(id) <= len(scenery.data.world.objects) {
		o := scenery.data.world.objects[id - 1]
		name := scenery.data.world.models[o.model]
		name = name[strings.last_index_byte(name, '\\') + 1:]
		title = friendly_label(strings.trim_suffix(name, ".p3d"))
		sub = fmt.tprintf("Terrain object    ID %d", o.id)
	} else {return}
	w := min(a.w - 16, max(178, min(320, max(ui_width(title, true), ui_width(sub)) + 28)))
	if w < 96 {return}
	x := clamp(desk.x + 18, a.x + 6, a.x + a.w - w - 6)
	y := clamp(desk.y + 18, a.y + 6, a.y + a.h - 156)
	if x < desk.x + 12 {x = max(a.x + 6, desk.x - w - 16)}
	h := 58
	dialog_rect(r, x, y, w, h, Edge)
	if code != "" && thumbnail(r, code, {x + 4, y + 58, w - 8, 92}, true) {h += 96}
	dialog_rect(r, x, y, w, h, Border, true)
	ui_text(r, x + 12, y + 8, title, Ink, true, w - 22)
	ui_text(r, x + 12, y + 31, sub, Soft, false, w - 22)
}
