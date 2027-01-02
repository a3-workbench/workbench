// SPDX-License-Identifier: MPL-2.0
package terrain

import "../library"
import "../pbo"
import "core:fmt"
import "core:os"
import "core:strings"

Clutter_Model :: struct {
	path:                         string,
	slot:                         int,
	weight, scale_min, scale_max: f32,
}

Clutter :: struct {
	spacing:    f32,
	slot_count: int,
	paths:      [dynamic]string,
	surfaces:   [dynamic]Clutter_Surface,
}

@(private)
Clutter_Surface :: struct {
	pattern: string,
	models:  [dynamic]Clutter_Model,
}

destroy_clutter :: proc(c: ^Clutter) {
	for path in c.paths {delete(path)}
	for s in c.surfaces {delete(s.pattern); delete(s.models)}
	delete(c.paths)
	delete(c.surfaces)
	c^ = {}
}

// Surface is the lowercase texture leaf, with or without the _co suffix.
// The returned records borrow model paths from the loaded world.
clutter_models :: proc(c: ^Clutter, surface: string) -> []Clutter_Model {
	best: []Clutter_Model
	length := 0
	for s in c.surfaces {
		key := s.pattern
		if len(key) < length {continue}
		if strings.has_suffix(key, "*") {
			stem := key[:len(key) - 1]
			if !strings.has_prefix(surface, stem) &&
			   !(strings.has_suffix(stem, "_") && surface == stem[:len(stem) - 1]) {continue}
		} else if surface != key {continue}
		length = len(key)
		best = s.models[:]
	}
	return best
}

@(private)
clutter_data :: proc(path: string) -> []u8 {
	table, problem := pbo.open_terrain(path)
	if problem != "" {return nil}
	defer pbo.destroy(&table)
	for e in table.entries {
		if !strings.equal_fold(e.name, "config.bin") || e.stored_size > 8 << 20 {continue}
		f, err := os.open(path)
		if err != nil {return nil}
		defer os.close(f)
		if e.compressed {
			data, _ := pbo.read_compressed(f, e, 8 << 20)
			return data
		}
		data := make([]u8, int(e.stored_size))
		n, issue := os.read_full_at(f, data, e.offset)
		if issue == nil && n == len(data) {return data}
		delete(data)
	}
	return nil
}

@(private)
clutter_def :: proc(list: []Clutter_Def, name: string) -> ^Clutter_Def {
	if len(name) == 0 || len(name) > 160 {return nil}
	for i := len(list) - 1; i >= 0; i -= 1 {
		if strings.equal_fold(list[i].name, name) {return &list[i]}
	}
	return nil
}

@(private)
clutter_slot :: proc(c: ^Clutter, slots: ^map[string]int, model: string) -> int {
	path := library.canonical(model)
	if path == "" {return -1}
	if !strings.has_suffix(path, ".p3d") {
		full := strings.concatenate({path, ".p3d"})
		delete(path)
		path = full
	}
	if slot, ok := slots^[path]; ok {delete(path); return slot}
	slot := len(c.paths)
	append(&c.paths, path)
	slots^[path] = slot
	return slot
}

@(private)
link_clutter :: proc(cfg: ^Clutter_Config) -> (c: Clutter) {
	c.spacing = cfg.spacing
	slots: map[string]int
	defer delete(slots)
	for &s in cfg.surfaces {
		if len(s.files) < 2 || len(s.files) > 160 || s.character == "" {continue}
		surface := Clutter_Surface {
			pattern = strings.to_lower(s.files),
		}
		g := clutter_def(cfg.groups[:], s.character)
		if g != nil && g.name_count == g.weight_count {
			for i in 0 ..< g.name_count {
				weight := g.weights[i]
				if !(weight > 0 && weight <= 1) {continue}
				p := clutter_def(cfg.plants[:], g.names[i])
				if p == nil ||
				   !(p.scale_min > 0 && p.scale_max >= p.scale_min && p.scale_max <= 32) {continue}
				slot := clutter_slot(&c, &slots, p.model)
				if slot < 0 {continue}
				append(
					&surface.models,
					Clutter_Model{c.paths[slot], slot, weight, p.scale_min, p.scale_max},
				)
			}
		}
		append(&c.surfaces, surface)
	}
	c.slot_count = len(c.paths)
	return
}

// Altis and Stratis keep the shared surface tables in map_data. Additional
// definitions in the selected terrain's config take priority over defaults.
load_clutter :: proc(archive_path, world: string, addons := "") -> Clutter {
	if archive_path == "" || world == "" {return {}}
	root := addons if addons != "" else os.dir(archive_path)
	shared := fmt.aprintf("%s/map_data.pbo", root)
	defer delete(shared)
	base := clutter_data(shared)
	defer delete(base)
	local := clutter_data(archive_path)
	defer delete(local)
	cfg := Clutter_Config {
		spacing = 1,
	}
	defer delete(cfg.surfaces)
	defer delete(cfg.groups)
	defer delete(cfg.plants)
	parse_clutter(&cfg, string(base), "CAWorld")
	shared_count := len(cfg.plants)
	cfg.inherits_world = false
	parse_clutter(&cfg, string(local), world)
	// Malden uses CAWorld's shared clutter without declaring its own plants.
	if len(cfg.plants) > shared_count || !cfg.inherits_world {
		copy(cfg.plants[:], cfg.plants[shared_count:])
		resize(&cfg.plants, len(cfg.plants) - shared_count)
	}
	return link_clutter(&cfg)
}
