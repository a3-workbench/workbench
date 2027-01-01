// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/gameicons"
import "../../core/library"
import "../../core/mission"
import "core:fmt"
import "core:strings"
import sdl "vendor:sdl3"

Game_Icon :: struct {
	texture:    ^sdl.Texture,
	full_color: bool,
}

// This index belongs to the UI thread. The scenery worker has its own lazy
// archive tables and never touches these renderer-bound textures.
game_icons: struct {
	renderer: ^sdl.Renderer,
	index:    library.Index,
	classes:  map[string]Game_Icon,
	textures: map[string]^sdl.Texture,
}

destroy_game_icons :: proc() {
	for key in game_icons.classes {delete(key)}
	delete(game_icons.classes)
	for path, texture in game_icons.textures {
		if texture != nil {sdl.DestroyTexture(texture)}
		delete(path)
	}
	delete(game_icons.textures)
	library.destroy(&game_icons.index)
	game_icons = {}
}

load_game_icons :: proc(r: ^sdl.Renderer, addons: string) {
	destroy_game_icons()
	game_icons.renderer = r
	game_icons.index = library.open(addons)
}

upload_game_icon :: proc(icon: gameicons.Icon) -> ^sdl.Texture {
	image, ok := library.read_texture(&game_icons.index, icon.path, 64)
	if !ok {return nil}
	defer delete(image.pixels)
	// Both black and white glyphs occur in UI_F. Use coverage as a mask so
	// the current theme can tint either without dark fringes at the edges.
	if !icon.full_color {
		for i := 0; i < len(image.pixels); i += 4 {
			image.pixels[i], image.pixels[i + 1], image.pixels[i + 2] = 255, 255, 255
		}
	}
	texture := sdl.CreateTexture(
		game_icons.renderer,
		.RGBA32,
		.STATIC,
		i32(image.width),
		i32(image.height),
	)
	if texture == nil {return nil}
	if !sdl.UpdateTexture(texture, nil, raw_data(image.pixels), i32(image.width * 4)) {
		sdl.DestroyTexture(texture)
		return nil
	}
	sdl.SetTextureBlendMode(texture, sdl.BLENDMODE_BLEND)
	sdl.SetTextureScaleMode(texture, .LINEAR)
	return texture
}

cached_game_icon :: proc(p: mission.Entity) -> Game_Icon {
	if len(p.object_type) > 160 || len(p.kind) > 16 {return {}}
	player := player_slot(p)
	buf: [192]u8
	key := fmt.bprintf(buf[:], "%s:%t:%s", p.kind, player, p.object_type)
	if entry, found := game_icons.classes[key]; found {return entry}
	if len(game_icons.classes) >= 8192 {return {}}
	icon := gameicons.resolve(p.kind, p.object_type, player, character(p))
	entry := Game_Icon {
		full_color = icon.full_color,
	}
	if icon.path != "" {
		texture, found := game_icons.textures[icon.path]
		if !found && len(game_icons.textures) < 512 {
			texture = upload_game_icon(icon)
			game_icons.textures[strings.clone(icon.path)] = texture
		}
		entry.texture = texture
	}
	game_icons.classes[strings.clone(key)] = entry
	return entry
}

game_icon :: proc(
	r: ^sdl.Renderer,
	p: mission.Entity,
	x, y, size, color: int,
	angle := 0.0,
) -> bool {
	if r == nil || game_icons.renderer != r {return false}
	icon := cached_game_icon(p)
	if icon.texture == nil {return false}
	dest := sdl.FRect{f32(x) - f32(size) * 0.5, f32(y) - f32(size) * 0.5, f32(size), f32(size)}
	sdl.SetTextureColorMod(icon.texture, 0, 0, 0)
	for offset in ([4][2]f32{{-1, 0}, {0, 1}, {1, 0}, {0, -1}}) {
		shadow := dest
		shadow.x += offset.x
		shadow.y += offset.y
		sdl.RenderTextureRotated(r, icon.texture, nil, &shadow, angle, nil, {})
	}
	rgb := 0xffffff if icon.full_color else theme_color(color)
	sdl.SetTextureColorMod(icon.texture, u8(rgb >> 16), u8(rgb >> 8), u8(rgb))
	sdl.RenderTextureRotated(r, icon.texture, nil, &dest, angle, nil, {})
	return true
}
