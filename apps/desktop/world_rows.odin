// SPDX-License-Identifier: MPL-2.0
package main

import "core:sync"
import "core:thread"

Row_Pass :: proc(s: ^Scenery, c: ^Relief_Camera, first, end: int)

Row_Worker :: struct {
	worker:      ^thread.Thread,
	start, done: sync.Sema,
	scene:       ^Scenery,
	camera:      ^Relief_Camera,
	pass:        Row_Pass,
	first, end:  int,
}

run_rows :: proc(w: ^Row_Worker) {
	for {
		sync.wait(&w.start)
		if w.pass == nil {return}
		w.pass(w.scene, w.camera, w.first, w.end)
		sync.post(&w.done, 1)
	}
}

stop_rows :: proc(s: ^Scenery) {
	for &w in s.rows {
		if w.worker == nil {continue}
		w.pass = nil
		sync.post(&w.start, 1)
		thread.join(w.worker)
		thread.destroy(w.worker)
		w = {}
	}
}

// Both full-screen passes read immutable inputs and write independent rows.
// Wait for every stripe before submitting SDL commands or advancing the scene.
world_rows :: proc(s: ^Scenery, c: ^Relief_Camera, pass: Row_Pass, height := 0) {
	h := height if height > 0 else s.canvas.height
	if h * (height if height > 0 else s.canvas.width) < 160000 {
		pass(s, c, 0, h)
		return
	}
	count := len(s.rows) + 1
	for &w, i in s.rows {
		if w.worker == nil {
			w.scene = s
			w.worker = thread.create_and_start_with_poly_data(&w, run_rows)
		}
		w.camera, w.pass = c, pass
		w.first, w.end = h * i / count, h * (i + 1) / count
		sync.post(&w.start, 1)
	}
	pass(s, c, h * len(s.rows) / count, h)
	for &w in s.rows {sync.wait(&w.done)}
}
