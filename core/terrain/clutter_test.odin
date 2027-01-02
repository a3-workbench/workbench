// SPDX-License-Identifier: MPL-2.0
package terrain

import "../library"
import "core:fmt"
import "core:os"
import "core:strings"
import "core:testing"

@(test)
installed_clutter :: proc(t: ^testing.T) {
	root := os.get_env("A3WB_TEST_WORLDS", context.temp_allocator)
	if root == "" {return}
	archive := library.open(root)
	defer library.destroy(&archive)
	Case :: struct {
		world, texture: string,
		grid:           f32,
	}
	for item in ([4]Case{{"Malden", "gdt_grass_green_co", 1.2}, {"Altis", "gdt_grass_green_co", 1.2}, {"Stratis", "gdt_strdrygrass_co", 1.5}, {"Tanoa", "gdt_grass_short_co", 0.8}}) {
		src, _ := find_world(root, item.world, "")
		library.mount_world(&archive, src.path)
		defer destroy_source(&src)
		c := load_clutter(src.path, item.world, root)
		defer destroy_clutter(&c)
		models := clutter_models(&c, item.texture)
		fmt.println(item.world, c.spacing, c.slot_count, len(c.surfaces), len(models))
		testing.expect(t, c.spacing == item.grid && len(models) > 0)
		for m in models {
			data, ok := library.read_model(&archive, m.path)
			testing.expect(t, ok && len(data) > 4, m.path)
			delete(data)
			testing.expect(
				t,
				strings.has_suffix(m.path, ".p3d") && m.slot >= 0 && m.slot < c.slot_count,
			)
			testing.expect(t, m.weight > 0 && m.weight <= 1 && m.scale_max >= m.scale_min)
		}
		testing.expect(t, len(clutter_models(&c, "gdt_concrete_co")) == 0)
	}
}

@(test)
clutter_rules :: proc(t: ^testing.T) {
	cfg: Clutter_Config
	defer delete(cfg.surfaces)
	defer delete(cfg.groups)
	defer delete(cfg.plants)
	append(&cfg.surfaces, Clutter_Def{files = "Field_*", character = "Plants"})
	append(&cfg.surfaces, Clutter_Def{files = "field_bare_*", character = "Empty"})
	g := Clutter_Def {
		name         = "plants",
		name_count   = 3,
		weight_count = 3,
	}
	g.names[0], g.names[1], g.names[2] = "Grass", "unsafe", "grass"
	g.weights[0], g.weights[1], g.weights[2] = 0.25, 0.15, 0.05
	append(&cfg.groups, g)
	append(
		&cfg.plants,
		Clutter_Def{name = "grass", model = "Mod\\A", scale_min = 0.7, scale_max = 1.4},
	)
	append(&cfg.plants, Clutter_Def{name = "unsafe", model = "../A", scale_min = 1, scale_max = 1})
	c := link_clutter(&cfg)
	defer destroy_clutter(&c)
	for key in ([2]string{"field", "field_co"}) {
		models := clutter_models(&c, key)
		testing.expect(t, len(models) == 2 && c.slot_count == 1)
		if len(models) != 2 {return}
		testing.expect(t, models[0].path == "mod/a.p3d" && models[0].slot == models[1].slot)
		testing.expect(t, models[0].weight == 0.25 && models[1].weight == 0.05)
	}
	testing.expect(t, len(clutter_models(&c, "field_bare_co")) == 0)
	testing.expect(t, len(clutter_models(&c, "fields")) == 0)
	// A malformed reference must not disturb the previously parsed declarations.
	parse_clutter(
		&cfg,
		"\x00raP\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x01\x00CfgWorlds\x00\xff\xff\xff\xff",
		"Demo",
	)
	testing.expect(t, len(cfg.surfaces) == 2 && len(cfg.plants) == 2 && len(cfg.groups) == 1)
}
