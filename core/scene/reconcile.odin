// SPDX-License-Identifier: MPL-2.0
package scene

import "../mission"

Choice :: enum {
	Pending,
	Local,
	Disk,
}
Move :: struct {
	index:                 int,
	original, local, disk: [3]f64,
	choice:                Choice,
}
Review :: struct {
	// Points and source borrow the caller's local and disk snapshots.
	source:            string,
	points:            [dynamic]mission.Entity,
	moves:             [dynamic]Move,
	external_metadata: bool,
}

close_review :: proc(plan: ^Review) {
	delete(plan.points)
	delete(plan.moves)
	plan^ = {}
}

// A parser cannot enumerate every extension field or inactive chapter. Only
// discard a snapshot if we can reproduce it byte for byte from the base.
only_moves :: proc(base, candidate: string, points: []mission.Entity) -> bool {
	if base == candidate {return true}
	proof, err := positions_only(base, points)
	if err != .None {return false}
	defer delete(proof)
	return proof == candidate
}

unique_ids :: proc(points: []mission.Entity) -> bool {
	seen := make(map[int]bool)
	defer delete(seen)
	for p in points {
		if p.id < 0 || p.id in seen {return false}
		seen[p.id] = true
	}
	return true
}

// Keep the complete richer document. Index by Eden ID so reordering cannot
// redirect a move to another entity. Refuse missing or repurposed IDs.
review :: proc(base, local, disk: string) -> (Review, string) {
	if is_binary(base) != is_binary(local) || is_binary(base) != is_binary(disk) {
		return {}, "The mission format changed. Compare the files manually."
	}
	before, err := read(base)
	if err != .None {return {}, "Cannot read the original mission."}
	defer delete(before)
	ours, le := read(local)
	if le != .None {return {}, "Cannot read the local mission."}
	defer delete(ours)
	theirs, de := read(disk)
	if de != .None {return {}, "Cannot read the changed mission."}
	defer delete(theirs)
	if !unique_ids(before[:]) || !unique_ids(ours[:]) || !unique_ids(theirs[:]) {
		return {}, "Entity IDs must be unique to compare positions."
	}
	plan: Review
	side: []mission.Entity
	if only_moves(base, disk, theirs[:]) {
		plan.source = local
		plan.points = ours
		ours = nil
		side = theirs[:]
	} else if only_moves(base, local, ours[:]) {
		plan.external_metadata = true
		plan.source = disk
		plan.points = theirs
		theirs = nil
		side = ours[:]
	} else {
		return {}, "Both files contain changes beyond positions. Compare them manually."
	}
	indices := make(map[int]int)
	defer delete(indices)
	for p, i in plan.points {indices[p.id] = i}
	for p, i in before {
		at, found := indices[p.id]
		if !found ||
		   plan.points[at].kind != p.kind ||
		   plan.points[at].object_type != p.object_type {
			close_review(&plan)
			return {}, "An entity was removed or replaced. Compare the files manually."
		}
		a, b := plan.points[at].position, side[i].position
		if plan.external_metadata {a, b = b, a}
		if a == b {continue}
		if b == p.position {plan.points[at].position = a; continue}
		choice := Choice.Disk if a == p.position else Choice.Pending
		append(&plan.moves, Move{at, p.position, a, b, choice})
	}
	return plan, ""
}

merge_review :: proc(plan: ^Review) -> (string, Error) {
	for m in plan.moves {
		if m.choice == .Pending {return "", .Metadata_Mismatch}
		plan.points[m.index].position = m.local if m.choice == .Local else m.disk
	}
	return positions_only(plan.source, plan.points[:])
}
