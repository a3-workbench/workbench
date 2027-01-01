// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/scene"

chapter_title :: proc(index: int) -> string {
	titles := [4]string{"Mission", "Intro", "Outro (win)", "Outro (loss)"}
	if index < 0 || index >= len(titles) {return ""}
	return titles[index]
}

// Commit the edits to a private in-memory copy before changing sections.
// Existing views own slices of their source, so replace them together.
// Keep the original on-disk bytes for map_save's external change check.
switch_chapter :: proc(v: ^Preview, index: int) {
	m := &v.scene
	if m.dragging || index < 0 || index >= len(scene.Section_Names) {return}
	if len(m.data) == 0 {v.status = "Open a mission first."; return}
	if index == m.chapter {return}
	pending := map_dirty(m^)
	source, valid := encode_map(m)
	if !valid {v.status = "Could not preserve the active section. Check the mission edits."; return}
	defer delete(source)
	active, created, ok := scene.activate_section(source, index)
	if !ok {v.status = "Cannot open that section in this mission."; return}
	baseline := m.baseline if m.baseline != nil else m.data
	original := make([]u8, len(baseline))
	copy(original, baseline)
	if !open_data(v, v.path, transmute([]u8)active) {
		delete(original)
		return
	}
	v.scene.baseline = original
	v.scene.chapter = index
	v.scene.chapter_dirty = pending || created
	v.status = "Section created. Save a copy to keep it." if created else chapter_title(index)
}
