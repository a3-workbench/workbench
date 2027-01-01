// SPDX-License-Identifier: MPL-2.0
package main

import "core:fmt"
import "core:math"
import "core:os"
import "core:strings"

Height_Edit :: struct {
	cell:          int,
	before, after: f32,
}
Sculpt :: struct {
	active:              bool,
	mode, radius, power: int,
	changes:             [dynamic]Height_Edit,
	strokes:             [dynamic]int,
}
sculpt: Sculpt
brush_sizes := [5]int{15, 30, 60, 90, 150}
brush_power := [5]f32{0.25, 0.5, 1, 2, 5}

begin_sculpt :: proc(v: ^Preview) {
	if !altis(v) || len(desk.heights) != 4096 * 4096 {
		v.status = "Load Altis from the game folder first."
		return
	}
	desk.placing = 0
	sculpt = {
		active = true,
		radius = 2,
		power  = 2,
	}
	if desk.mode != .Relief {view_command(v, .Split)}
	if desk.camera.distance > 1300 {desk.camera.distance = 480}
	v.status = "Click the terrain to apply a brush. Export a script before leaving."
}

undo_sculpt :: proc() {
	if len(sculpt.strokes) == 0 {return}
	start := pop(&sculpt.strokes)
	for len(sculpt.changes) > start {
		change := pop(&sculpt.changes)
		desk.heights[change.cell] = change.before
	}
	scenery.ready = false
	scenery.base.valid = false
}

reset_sculpt :: proc() {
	if !sculpt.active {return}
	for len(sculpt.strokes) > 0 {undo_sculpt()}
	delete(sculpt.changes)
	delete(sculpt.strokes)
	sculpt = {}
}

brush :: proc(
	h: []f32,
	n: int,
	center: [2]int,
	radius, mode: int,
	power: f32,
	history: ^[dynamic]Height_Edit,
) {
	if len(h) != n * n ||
	   radius <= 0 ||
	   center.x < 0 ||
	   center.y < 0 ||
	   center.x >= n ||
	   center.y >= n {return}
	target := h[center.y * n + center.x]
	start := len(history^)
	for y in max(0, center.y - radius) ..= min(n - 1, center.y + radius) {
		for x in max(0, center.x - radius) ..= min(n - 1, center.x + radius) {
			dx, dz := x - center.x, y - center.y
			d := math.sqrt(f32(dx * dx + dz * dz)) / f32(radius)
			if d >= 1 {continue}
			w := (1 - d) * (1 - d) * (1 + 2 * d)
			i := y * n + x
			delta := power
			switch mode {
			case 1:
				delta = -power
			case 2:
				delta = clamp(target - h[i], -power, power)
			case 3:
				if x == 0 || x == n - 1 || y == 0 || y == n - 1 {continue}
				avg := (h[i - 1] + h[i + 1] + h[i - n] + h[i + n]) * 0.25
				delta = clamp(avg - h[i], -power, power)
			}
			next := h[i] + delta * w
			if next != h[i] {append(history, Height_Edit{i, h[i], next})}
		}
	}
	for change in history^[start:] {h[change.cell] = change.after}
}

terrain_script :: proc(changes: []Height_Edit, heights: []f32) -> string {
	seen: map[int]bool
	defer delete(seen)
	b: strings.Builder
	strings.write_string(
		&b,
		"if (!isServer || {worldName != \"Altis\"}) exitWith {};\nsetTerrainHeight [[\n",
	)
	for edit in changes {
		i := edit.cell
		if seen[i] {continue}
		if len(seen) > 0 {strings.write_string(&b, ",\n")}
		seen[i] = true
		fmt.sbprintf(
			&b,
			"    [%.1f, %.1f, %.3f]",
			f64(i % 4096) * 7.5,
			f64(i / 4096) * 7.5,
			heights[i],
		)
	}
	strings.write_string(&b, "\n], true];\n")
	return strings.to_string(b)
}

export_sculpt :: proc(v: ^Preview) {
	if len(sculpt.changes) == 0 {v.status = "Apply a brush first."; return}
	if v.path == "" {v.status = "Open an Altis mission to export a script."; return}
	source := terrain_script(sculpt.changes[:], desk.heights)
	defer delete(source)
	for i in 1 ..= 999 {
		name := fmt.tprintf("%s/terrain-%d.sqf", os.dir(v.path), i)
		f, err := os.open(name, {.Create, .Excl, .Write})
		if err == .Exist {continue}
		if err != nil {break}
		n, problem := os.write(f, transmute([]u8)source)
		closed := os.close(f)
		if n != len(source) || problem != nil || closed != nil {_ = os.remove(name); break}
		v.status = "Saved terrain script beside mission.sqm."
		return
	}
	v.status = "Could not create a terrain script."
}
