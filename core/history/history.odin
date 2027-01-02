// SPDX-License-Identifier: MPL-2.0
package history

import "../mission"

Move :: struct {
	index:         int,
	before, after: [3]f64,
}

// Entity strings borrow the document or the prop catalogue for its lifetime.
Transform :: struct {
	index:         int,
	before, after: mission.Entity,
}

remember_batch :: proc(h: ^History, edits: []Transform) {
	if len(edits) == 0 {return}
	batch := make([]Transform, len(edits))
	copy(batch, edits)
	record(h, {action = .Batch, batch = batch, move = {index = batch[0].index}})
}

Change :: struct {
	batch:  []Transform,
	action: enum {
		Batch,
		Move,
		Add,
		Remove,
	},
	move:   Move,
	entity: mission.Entity,
}
History :: struct {
	changes:       [dynamic]Change,
	cursor, saved: int,
}

destroy :: proc(h: ^History) {
	for change in h.changes {delete(change.batch)}
	delete(h.changes)
	h^ = {}
}

dirty :: proc(h: History) -> bool {return h.cursor != h.saved}

record :: proc(h: ^History, change: Change) {
	if h.saved > h.cursor {h.saved = -1}
	for discarded in h.changes[h.cursor:] {delete(discarded.batch)}
	resize(&h.changes, h.cursor)
	if h.cursor == 256 {
		delete(h.changes[0].batch)
		copy(h.changes[:255], h.changes[1:])
		resize(&h.changes, 255)
		h.cursor -= 1
		h.saved = max(-1, h.saved - 1)
	}
	append(&h.changes, change)
	h.cursor += 1
}

remember :: proc(h: ^History, move: Move) {
	if move.before != move.after {record(h, {action = .Move, move = move})}
}

add :: proc(h: ^History, points: ^[dynamic]mission.Entity, p: mission.Entity) {
	record(h, {action = .Add, entity = p, move = {index = len(points^)}})
	append(points, p)
}

remove :: proc(h: ^History, points: ^[dynamic]mission.Entity, index: int) {
	if index < 0 || index >= len(points^) {return}
	record(h, {action = .Remove, entity = points[index], move = {index = index}})
	ordered_remove(points, index)
}

// Returns -2 for no action and -1 if the selection was removed.
step :: proc(h: ^History, points: ^[dynamic]mission.Entity, redo: bool) -> int {
	index := h.cursor if redo else h.cursor - 1
	if index < 0 || index >= len(h.changes) {return -2}
	edit := h.changes[index]
	i := edit.move.index
	h.cursor += 1 if redo else -1
	if edit.action ==
	   .Batch {for t in edit.batch {points[t.index] = t.after if redo else t.before}} else if edit.action == .Move {
		points[i].position = edit.move.after if redo else edit.move.before
	} else if (edit.action == .Add) == redo {
		append(points, edit.entity)
		for j := len(points^) - 1; j > i; j -= 1 {points[j] = points[j - 1]}
		points[i] = edit.entity
	} else {
		ordered_remove(points, i)
		return -1
	}
	return i
}
