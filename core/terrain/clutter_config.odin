// SPDX-License-Identifier: MPL-2.0
package terrain

import "../rap"
import "core:strings"

// These records borrow their strings from the two config buffers until linking.
@(private)
Clutter_Def :: struct {
	name, files, character, model: string,
	scale_min, scale_max:          f32,
	names:                         [64]string,
	weights:                       [64]f32,
	name_count, weight_count:      int,
}

@(private)
Clutter_Config :: struct {
	surfaces, groups, plants: [dynamic]Clutter_Def,
	spacing:                  f32,
	inherits_world:           bool,
}

@(private)
Clutter_Section :: enum {
	Root,
	Worlds,
	World,
	Plants,
	Surfaces,
	Groups,
	Record,
}

@(private)
clutter_number :: proc(r: ^rap.Reader, kind: u8) -> f32 {
	if kind == 1 {return transmute(f32)u32(rap.word(r))}
	if kind == 2 {return f32(i32(rap.word(r)))}
	rap.skip_value(r, kind, 0)
	return 0
}

@(private)
clutter_array :: proc(r: ^rap.Reader, d: ^Clutter_Def, key: string) {
	names := strings.equal_fold(key, "names")
	if !names && !strings.equal_fold(key, "probability") {rap.skip_value(r, 3, 0); return}
	n := rap.count(r)
	if n > len(d.names) {r.err = .Limit; return}
	if names {d.name_count = n} else {d.weight_count = n}
	for i in 0 ..< n {
		kind := rap.octet(r)
		if names && kind == 0 {d.names[i] = rap.text(r)} else if !names {
			d.weights[i] = clutter_number(r, kind)
		} else {rap.skip_value(r, kind, 0)}
		if r.err != .None {return}
	}
}

@(private)
clutter_child :: proc(
	cfg: ^Clutter_Config,
	r: ^rap.Reader,
	section: Clutter_Section,
	world, key: string,
	off: int,
) {
	if off < r.at || off >= len(r.data) {r.err = .Malformed; return}
	if len(key) > 160 || len(key) == 0 {return}
	next: Clutter_Section
	list: ^[dynamic]Clutter_Def
	#partial switch section {
	case .Root:
		if strings.equal_fold(key, "CfgWorlds") {next = .Worlds}
		if strings.equal_fold(key, "CfgSurfaces") {next = .Surfaces}
		if strings.equal_fold(key, "CfgSurfaceCharacters") {next = .Groups}
	case .Worlds:
		if strings.equal_fold(key, world) {next = .World}
	case .World:
		if strings.equal_fold(key, "Clutter") {next = .Plants}
	case .Plants:
		list = &cfg.plants
	case .Surfaces:
		list = &cfg.surfaces
	case .Groups:
		list = &cfg.groups
	}
	if list != nil {
		if len(list^) >= 512 {return}
		next = .Record
	}
	if next == .Root {return}
	save := r.at
	r.at = off
	d := clutter_section(cfg, r, next, world)
	r.at = save
	if list != nil && r.err == .None {
		d.name = key
		append(list, d)
	}
}

@(private)
clutter_section :: proc(
	cfg: ^Clutter_Config,
	r: ^rap.Reader,
	section: Clutter_Section,
	world: string,
) -> (
	d: Clutter_Def,
) {
	d.scale_min, d.scale_max = 1, 1
	parent := rap.text(r)
	if section == .World {cfg.inherits_world = strings.equal_fold(parent, "CAWorld")}
	count := rap.count(r)
	for _ in 0 ..< count {
		switch rap.octet(r) {
		case 0:
			key := rap.text(r)
			off := rap.word(r)
			clutter_child(cfg, r, section, world, key, off)
		case 1:
			kind := rap.octet(r)
			key := rap.text(r)
			if kind == 0 {
				value := rap.text(r)
				if strings.equal_fold(key, "model") {d.model = value}
				if strings.equal_fold(key, "files") {d.files = value}
				if strings.equal_fold(key, "character") {d.character = value}
			} else {
				value := clutter_number(r, kind)
				if strings.equal_fold(key, "scaleMin") {d.scale_min = value}
				if strings.equal_fold(key, "scaleMax") {d.scale_max = value}
				if section == .World &&
				   strings.equal_fold(key, "clutterGrid") &&
				   value >= 0.1 &&
				   value <= 64 {cfg.spacing = value}
			}
		case 2:
			key := rap.text(r)
			if section == .Record {clutter_array(r, &d, key)} else {rap.skip_value(r, 3, 0)}
		case 3, 4:
			rap.text(r)
		case 5:
			rap.word(r)
			rap.text(r)
			rap.skip_value(r, 3, 0)
		case:
			r.err = .Unsupported
		}
		if r.err != .None {return}
	}
	return
}

@(private)
parse_clutter :: proc(cfg: ^Clutter_Config, data, world: string) {
	if len(data) < 20 || data[:4] != "\x00raP" {return}
	r := rap.Reader {
		data   = data,
		at     = 16,
		budget = 150000,
	}
	s, g, p, spacing := len(cfg.surfaces), len(cfg.groups), len(cfg.plants), cfg.spacing
	_ = clutter_section(cfg, &r, .Root, world)
	if r.err != .None {
		resize(&cfg.surfaces, s)
		resize(&cfg.groups, g)
		resize(&cfg.plants, p)
		cfg.spacing = spacing
		cfg.inherits_world = false
	}
}
