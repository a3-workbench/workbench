// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/terrain"
import "core:strings"

submerged_sites :: proc(world: ^terrain.World) -> [dynamic]int {
	sites := make([dynamic]int)
	kinds := make([]int, len(world.models))
	defer delete(kinds)
	for name, i in world.models {
		if strings.contains(name, "wreck") || strings.contains(name, "ship") {
			kinds[i] = 1
		} else if strings.contains(name, "structures") ||
		   strings.contains(name, "pier") ||
		   strings.contains(name, "ruin") {
			kinds[i] = 2
		}
	}
	for group in 1 ..= 2 {
		for obj, i in world.objects {
			if obj.position.y >= -2 ||
			   int(obj.model) >= len(kinds) ||
			   kinds[obj.model] != group {continue}
			append(&sites, i)
			if len(sites) == 4096 {return sites}
		}
	}
	return sites
}

next_submerged :: proc(v: ^Preview) {
	if !has_elevation(v) {v.status = "Load a terrain to find submerged structures."; return}
	if scene_cutoff() ==
	   0 {v.status = "Enable objects in Graphics to see submerged structures."; return}
	s := &scenery
	if !scene_available(s) {
		s.find_site = s.worker != nil
		v.status =
			"Loading underwater locations…" if s.find_site else "No static scenery available."
		return
	}
	s.find_site = false
	sites := s.data.sites
	if len(sites) == 0 {v.status = "No submerged structures found in this terrain."; return}
	if !underwater_view {viewport_option(v, .Underwater)}
	s.site %= len(sites)
	obj := s.data.world.objects[sites[s.site]]
	s.site += 1
	desk.camera = {
		center   = {f64(obj.position.x), f64(obj.position.z)},
		distance = 36,
		pitch    = 0.48,
		yaw      = 1.2,
	}
	desk.mode = .Relief if desk.mode != .Split else .Split
	v.scene.center = desk.camera.center
	v.status = "Submerged structure. Run the command again for the next location."
}
