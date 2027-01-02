// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/input"
import "../../core/scene"
import "core:fmt"
import "core:os"
import sdl "vendor:sdl3"

Mission_Review :: struct {
	active:         bool,
	local:          string,
	disk:           []u8,
	plan:           scene.Review,
	first, pending: int,
}

end_review :: proc(v: ^Preview) {
	scene.close_review(&v.review.plan)
	delete(v.review.local)
	delete(v.review.disk)
	v.review = {}
}

begin_review :: proc(v: ^Preview) {
	m := &v.scene
	if len(m.data) == 0 || len(v.path) < 5 {v.status = "Open a mission first."; return}
	if v.review.active || m.dragging {return}
	disk, ok := input.read(v.path, 32 << 20)
	if !ok {v.status = "Cannot read the mission on disk."; return}
	base := m.baseline if m.baseline != nil else m.data
	if string(disk) == string(base) {delete(disk); v.status = "No changes on disk."; return}
	local, valid := encode_map(m)
	if !valid {delete(disk); v.status = "Cannot verify local edits."; return}
	plan, reason := scene.review(string(base), local, string(disk))
	if reason != "" {
		delete(local)
		delete(disk)
		v.status = reason
		return
	}
	v.review = {
		active = true,
		local  = local,
		disk   = disk,
		plan   = plan,
	}
	for move in plan.moves {if move.choice == .Pending {v.review.pending += 1}}
}

export_review :: proc(v: ^Preview) {
	d := &v.review
	if !d.active || d.pending != 0 {return}
	out, err := scene.merge_review(&d.plan)
	if err != .None {end_review(v); v.status = "Could not verify the merged mission."; return}
	defer delete(out)
	current, ok := input.read(v.path, 32 << 20)
	defer delete(current)
	if !ok || string(current) != string(d.disk) {
		end_review(v)
		v.status = "Mission changed again. Review external edits before saving."
		return
	}
	end_review(v)
	save_snapshot(v, out, "merged")
}

recover_local :: proc(v: ^Preview) {
	if len(v.scene.data) == 0 || len(v.path) < 5 {v.status = "Open a mission first."; return}
	out, ok := encode_map(&v.scene)
	if !ok {v.status = "Could not verify local edits."; return}
	defer delete(out)
	save_snapshot(v, out, "local")
}

save_snapshot :: proc(v: ^Preview, out, suffix: string) {
	stem := v.path[:len(v.path) - 4]
	for n in 1 ..= 999 {
		path := fmt.tprintf("%s-%s-%d.sqm", stem, suffix, n)
		result := scene.write_copy(path, out)
		if result == .Exists {continue}
		if result != .None {v.status = "Could not save a copy beside the mission."; return}
		delete(v.exported)
		v.exported = fmt.aprintf("Saved %s. Local edits remain open.", os.base(path))
		v.status = v.exported
		return
	}
	v.status = "No free export name beside the mission."
}

review_rows :: proc() -> int {return clamp((desk.h - 190) / 58, 1, 7)}

review_action :: proc(v: ^Preview, cmd: Command, arg := 0) {
	d := &v.review
	if !d.active {return}
	#partial switch cmd {
	case .Close:
		end_review(v)
	case .Review_Page:
		d.first = clamp(d.first + arg, 0, max(0, len(d.plan.moves) - review_rows()))
	case .Review_Local, .Review_External:
		if arg < 0 || arg >= len(d.plan.moves) {return}
		m := &d.plan.moves[arg]
		if m.choice == .Pending {d.pending -= 1}
		m.choice = .Local if cmd == .Review_Local else .Disk
	case .Review_Save:
		export_review(v)
	}
}

review_event :: proc(v: ^Preview, r: ^sdl.Renderer, e: ^sdl.Event) -> bool {
	if !v.review.active {return false}
	#partial switch e.type {
	case .QUIT, .WINDOW_CLOSE_REQUESTED:
		end_review(v)
		return false
	case .KEY_DOWN:
		#partial switch e.key.scancode {
		case .ESCAPE:
			end_review(v)
		case .PAGEUP:
			review_action(v, .Review_Page, -review_rows())
		case .PAGEDOWN:
			review_action(v, .Review_Page, review_rows())
		}
	case .MOUSE_WHEEL:
		delta := int(e.wheel.y)
		review_action(v, .Review_Page, delta if e.wheel.direction == .FLIPPED else -delta)
	case .MOUSE_MOTION, .MOUSE_BUTTON_DOWN:
		if !sdl.ConvertEventToRenderCoordinates(r, e) {return true}
		if e.type ==
		   .MOUSE_MOTION {desk.x = int(e.motion.x); desk.y = int(e.motion.y); return true}
		desk.x = int(e.button.x); desk.y = int(e.button.y)
		if e.button.button == sdl.BUTTON_LEFT {
			for b in desk.buttons[:desk.count] {
				if inside(b.box) {review_action(v, b.cmd, b.arg); break}
			}
		}
	}
	return true
}
