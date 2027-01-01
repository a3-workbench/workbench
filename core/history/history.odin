// SPDX-License-Identifier: MPL-2.0
package history

import "../mission"

Move :: struct {
	index:         int,
	before, after: [3]f64,
}

History :: struct {
	moves:         [dynamic]Move,
	cursor, saved: int,
}

destroy :: proc(h: ^History) {
	delete(h.moves)
	h^ = {}
}

dirty :: proc(h: History) -> bool {return h.cursor != h.saved}

// Store a drag as one edit, irrespective of the number of pointer events.
remember :: proc(h: ^History, change: Move) {
	if change.before == change.after {return}
	if h.saved > h.cursor {h.saved = -1}
	resize(&h.moves, h.cursor)
	if h.cursor == 256 {
		copy(h.moves[:255], h.moves[1:])
		resize(&h.moves, 255)
		h.cursor -= 1
		h.saved = max(-1, h.saved - 1)
	}
	append(&h.moves, change)
	h.cursor += 1
}

step :: proc(h: ^History, points: []mission.Entity, redo: bool) -> int {
	index := h.cursor if redo else h.cursor - 1
	if index < 0 || index >= len(h.moves) {return -1}
	edit := h.moves[index]
	points[edit.index].position = edit.after if redo else edit.before
	h.cursor += 1 if redo else -1
	return edit.index
}
