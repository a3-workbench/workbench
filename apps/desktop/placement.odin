// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/history"
import "../../core/mission"
import "../../core/scene"
import "core:fmt"
import sdl "vendor:sdl3"

Prop :: struct {
	name, class: string,
	icon_id:     Icon,
}
catalogue := [?]Prop {
	{"Container, blue", "Land_Cargo20_blue_F", .Box},
	{"Container, green", "Land_Cargo20_military_green_F", .Box},
	{"Container, long", "Land_Cargo40_grey_F", .Box},
	{"Storage crate", "Land_CargoBox_V1_F", .Box},
	{"Trigger, 50 m", "EmptyDetectorAreaR50", .Target},
	{"Cargo house", "Land_Cargo_House_V1_F", .Home},
	{"Cargo headquarters", "Land_Cargo_HQ_V1_F", .Home},
	{"Watchtower", "Land_Cargo_Tower_V1_F", .Home},
	{"Patrol post", "Land_Cargo_Patrol_V1_F", .Home},
	{"Gate", "Land_BarGate_F", .Layout},
	{"Sandbag wall", "Land_BagFence_Long_F", .Layers},
	{"Sandbag corner", "Land_BagFence_Corner_F", .Layers},
	{"Sandbag end", "Land_BagFence_End_F", .Layers},
	{"Water barrel", "Land_BarrelWater_F", .Box},
	{"Empty barrel", "Land_BarrelEmpty_F", .Box},
	{"Fuel can", "Land_CanisterFuel_F", .Box},
	{"Camp light", "Land_Camping_Light_F", .Sun},
	{"Camping chair", "Land_CampingChair_V1_F", .Layout},
	{"Camping table", "Land_CampingTable_F", .Layout},
	{"Rifleman, NATO", "B_Soldier_F", .Character},
	{"Rifleman, CSAT", "O_Soldier_F", .Character},
	{"Rifleman, AAF", "I_Soldier_F", .Character},
	{"Hunter MRAP", "B_MRAP_01_F", .Box},
	{"HEMTT transport", "B_Truck_01_transport_F", .Box},
	{"M2A1 Slammer tank", "B_MBT_01_cannon_F", .Box},
	{"MH-9 Hummingbird helicopter", "B_Heli_Light_01_F", .Box},
	{"UH-80 Ghost Hawk helicopter", "B_Heli_Transport_01_F", .Box},
	{"AH-99 Blackfoot helicopter", "B_Heli_Attack_01_F", .Box},
	{"A-164 Wipeout jet", "B_Plane_CAS_01_F", .Box},
	{"F/A-181 Black Wasp II jet", "B_Plane_Fighter_01_F", .Box},
	{"Speedboat minigun", "B_Boat_Armed_01_minigun_F", .Box},
	{"USS Freedom aircraft carrier", "Land_Carrier_01_base_F", .Box},
}

prop_first: int

prop_menu :: proc(r: ^sdl.Renderer) {
	desk.count = 0
	x := (desk.w - 540) / 2
	y := 92
	visible := min(len(catalogue), max(1, (desk.h - 210) / 32))
	entries := make([]int, prop_count(), context.temp_allocator)
	count := 0
	for i in 0 ..< len(entries) {
		p := prop_at(i)
		if matches(p.name, desk.query) || matches(p.class, desk.query) {
			entries[count] = i
			count += 1
		}
	}
	desk.choice = clamp(desk.choice, 0, max(0, count - 1))
	first := max(0, desk.choice - visible + 1)
	prop_first = first
	h := 91 + max(1, min(count, visible)) * 32
	dialog_rect(r, x + 4, y + 5, 540, h, Edge)
	dialog_rect(r, x, y, 540, h, Pane)
	dialog_rect(r, x, y, 540, h, Border, true)
	ui_text(r, x + 16, y + 12, "Place object", Ink, true)
	label := fmt.tprintf("%d matches", count)
	if scenery.worker != nil {label = "Loading…"}
	ui_text(r, x + 516 - ui_width(label), y + 12, label, Soft)
	dialog_rect(r, x + 12, y + 40, 516, 32, Edge)
	icon(r, x + 22, y + 48, .Search, Soft)
	ui_text(r, x + 48, y + 47, fmt.tprintf("%s|", desk.query), Ink, false, 460)
	if count == 0 {ui_text(r, x + 18, y + 88, "No matching objects", Soft)}
	for i, j in entries[first:min(count, first + visible)] {
		p := prop_at(i)
		b := Region{x + 8, y + 80 + j * 32, 524, 32}
		if register(b, .Choose_Prop, i) ||
		   desk.choice == first + j {dialog_rect(r, b.x, b.y, b.w, b.h, Chosen)}
		icon(r, x + 20, b.y + 8, p.icon_id, Accent)
		ui_text(r, x + 49, b.y + 7, p.name, Ink, false, 190)
		ui_text(r, x + 246, b.y + 7, p.class, Soft, false, 277)
	}
}

start_placement :: proc(v: ^Preview) {
	m := &v.scene
	if len(m.data) == 0 {v.status = "Open or create a mission first."; return}
	if m.next_id < 0 {
		id, ok := scene.next_id(string(m.data))
		if !ok {v.status = "Cannot allocate an ID in this mission."; return}
		m.next_id = id
	}
	desk.placing = 0
	if editor_mods() != "" {_ = scene_available(&scenery)}
	start_input(.Props)
}

place_at :: proc(v: ^Preview, location: [3]f64) -> bool {
	m := &v.scene
	if desk.placing <= 0 || m.next_id < 0 || m.next_id >= 0x7fffffff {return false}
	if desk.placing > prop_count() {return false}
	prop := prop_at(desk.placing - 1)
	class, side := retain_prop(m, desk.placing - 1)
	point := mission.Entity {
		id          = m.next_id,
		kind        = "Trigger" if prop.icon_id == .Target else "Object",
		object_type = class,
		unit_side   = side,
		position    = location,
	}
	history.add(&m.history, &m.points, point)
	clear(&m.companions); m.selected = len(m.points) - 1
	m.next_id += 1
	desk.search = ""
	reveal_selection = true
	desk.placing = 0
	desk.move = true
	refresh_bounds(m)
	v.status = "Object placed. Save a copy to keep your changes."
	return true
}

point_on_map :: proc(m: ^Mission_Map, a: Region) -> [3]f64 {
	scale := map_scale(m, a.w, a.h)
	return {
		m.center.x + f64(desk.x - a.x - a.w / 2) / scale,
		0,
		m.center.y - f64(desk.y - a.y - a.h / 2) / scale,
	}
}

on_ground :: proc(x, z: f64) -> (f64, bool) {
	grid := active_grid()
	if len(active_heights()) != grid.side * grid.side ||
	   x < 0 ||
	   x > grid.extent ||
	   z < 0 ||
	   z > grid.extent {return 0, false}
	height, _ := relief_sample(active_heights(), {x, z}, grid)
	return height, true
}

place_pointer :: proc(v: ^Preview, a: Region) -> bool {
	if desk.placing <= 0 || !inside(a) {return false}
	pos: [3]f64
	if inside(camera_area(a)) {
		if prop_at(desk.placing - 1).icon_id != .Target {
			if contact, building, valid := floor_pick(&v.scene, camera_area(a)); building {
				if !valid {v.status = "Choose a flat surface or hold Shift for terrain."; return true}
				if !place_at(v, contact) {v.status = "Placement failed."}
				return true
			}
		}
		ok: bool
		pos, ok = terrain_hit(camera_area(a), active_heights(), desk.camera, desk.x, desk.y)
		if !ok {v.status = "Click a point on the terrain."; return true}
	} else {pos = point_on_map(&v.scene, map_area(a))}
	if desk.snap {pos.x = snap_position(pos.x); pos.z = snap_position(pos.z)}
	if abs(pos.x) > 1e8 ||
	   abs(pos.z) > 1e8 {v.status = "Outside the supported map range."; return true}
	if has_elevation(v) {
		ok: bool
		pos.y, ok = map_elevation(v, pos.x, pos.z)
		if !ok {v.status = "Click inside the terrain."; return true}
	}
	if !place_at(v, pos) {v.status = "Placement failed."}
	return true
}

placement_cursor :: proc(r: ^sdl.Renderer, a: Region) {
	if desk.placing <= 0 || !inside(a) || desk.menu != 0 || desk.typing != .None {return}
	x, y := desk.x, desk.y
	name := prop_at(desk.placing - 1).name
	dialog_rect(r, x - 12, y - 1, 25, 3, Edge)
	dialog_rect(r, x - 1, y - 12, 3, 25, Edge)
	dialog_rect(r, x - 11, y, 23, 1, Accent)
	dialog_rect(r, x, y - 11, 1, 23, Accent)
	w := ui_width(name) + 20
	x = clamp(x + 16, a.x, a.x + a.w - w)
	y = clamp(y + 16, a.y, a.y + a.h - 28)
	dialog_rect(r, x, y, w, 28, Edge)
	ui_text(r, x + 10, y + 5, name, Accent)
}

// Preserve the visual scale while refitting the overview bounds.
refresh_bounds :: proc(m: ^Mission_Map) {
	a := map_area(layout())
	before := map_scale(m, a.w, a.h)
	map_bounds(m)
	if len(m.points) == 0 {m.origin = m.center}
	m.zoom = clamp(m.zoom * before / map_scale(m, a.w, a.h), 0.001, 4096)
}

prop_command :: proc(v: ^Preview, cmd: Command, arg: int) {
	m := &v.scene
	#partial switch cmd {
	case .New_Mission:
		if map_dirty(m^) || v.texture_dirty {v.status = "Save your edits first."; return}
		choose_file(desk.window, true)
	case .Props:
		start_placement(v)
	case .Choose_Prop:
		if arg >= 0 && arg < prop_count() {desk.placing = arg + 1}
	case .Remove_Prop:
		if m.selected < 0 {return}
		if m.selected < m.original_count {
			v.status = "Only objects added in this session can be removed."
			return
		}
		history.remove(&m.history, &m.points, m.selected)
		clear(&m.companions); m.selected = -1
		refresh_bounds(m)
	}
}

create_mission :: proc(v: ^Preview, path: string) {
	if map_dirty(v.scene) ||
	   v.texture_dirty ||
	   script_dirty() {v.status = "Save your edits first."; return}
	status := scene.export_copy(path, mission.new_document(), nil)
	if status != .None {v.status = "Choose an unused .sqm file in a writable folder."; return}
	stop_input()
	if open_map(v, path) {v.status = "Mission created. Press P to place an object."}
}
