// SPDX-License-Identifier: MPL-2.0
package main

import "core:fmt"
import "core:os"
import "core:strings"

// Both sources are local user choices. Never accept a mount from an SQM.
editor_mods :: proc() -> string {
	selected := selected_mods()
	env := os.get_env("A3WB_MODS", context.temp_allocator)
	if selected == "" {return env}
	if env == "" {return selected}
	return fmt.tprintf("%s;%s", selected, env)
}

reload_selected_mods :: proc(v: ^Preview) {
	desk.placing = 0
	destroy_browser()
	s := &scenery
	finish_scenery(s)
	// Preserve the active island and its elevation-only fallback while
	// rebuilding the archive index. No mission data is replaced.
	source := s.data.source
	s.data.source = {}
	atlas := s.gpu.ground.atlas
	s.gpu.ground.atlas = {}
	saved: Patch
	if secondary_active() && island_cache.window.metres <= 0 {saved = s.patch; s.patch = {}}
	switch_scenery(source)
	s.gpu.ground.atlas = atlas
	s.patch = saved
	if s.root != "" || source.path != "" {
		_ = scene_available(s)
		v.status = "Mod selection saved. Press P to browse units and objects."
	} else {v.status = "Mods saved. Choose the Arma 3 game folder to load unit models."}
}

prop_count :: proc() -> int {
	if scenery.worker != nil {return len(catalogue)}
	return len(catalogue) + len(scenery.data.archive.placeable)
}

prop_at :: proc(i: int) -> Prop {
	if i < 0 || i >= prop_count() {return {}}
	if i < len(catalogue) {return catalogue[i]}
	p := scenery.data.archive.placeable[i - len(catalogue)]
	name := p.title
	if name == "" {name = friendly_label(p.class)}
	return {name, p.class, .Character if p.side != "" else .Box}
}

// Added entities and their undo records outlive changes to the mod list.
retain_prop :: proc(m: ^Mission_Map, i: int) -> (class, side: string) {
	if i < len(catalogue) {return catalogue[i].class, ""}
	item := scenery.data.archive.placeable[i - len(catalogue)]
	name := strings.clone(item.class)
	append(&m.added_classes, name)
	return name, item.side
}
