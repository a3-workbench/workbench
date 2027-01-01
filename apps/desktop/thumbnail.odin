// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/pbo"
import "core:fmt"
import "core:image/jpeg"
import "core:os"
import "core:strings"
import sdl "vendor:sdl3"

Thumbnail_Source :: struct {
	archive: string,
	offset:  i64,
	length:  int,
}

@(private = "file")
previews: struct {
	archives: [dynamic]string,
	entries:  map[string]Thumbnail_Source,
	slots:    [2]Thumbnail_Cache,
}

Thumbnail_Cache :: struct {
	selected: string,
	texture:  ^sdl.Texture,
	w, h:     int,
}

destroy_previews :: proc() {
	for slot in previews.slots {if slot.texture != nil {sdl.DestroyTexture(slot.texture)}; delete(slot.selected)}
	for key in previews.entries {delete(key)}
	delete(previews.entries)
	for path in previews.archives {delete(path)}
	delete(previews.archives)
	previews = {}
}

// Keep offsets only. Never extract a PBO path or derive a filesystem path from a class.
index_previews :: proc(dir: string) {
	files, _ := os.read_directory_by_path(dir, 8192, context.temp_allocator)
	for file in files {
		if len(previews.archives) >= 64 || len(previews.entries) >= 32768 {return}
		if file.type != .Regular || len(file.name) > 128 {continue}
		name := strings.to_lower(file.name, context.temp_allocator)
		if !strings.has_prefix(name, "editorpreviews") ||
		   !strings.has_suffix(name, ".pbo") {continue}
		archive := fmt.aprintf("%s/%s", dir, file.name)
		append(&previews.archives, archive)
		index, err := pbo.open(archive)
		if err != "" {continue}
		defer pbo.destroy(&index)
		for entry in index.entries {
			if len(previews.entries) >= 32768 {return}
			if entry.compressed ||
			   entry.stored_size < 4 ||
			   entry.stored_size > 2 << 20 ||
			   len(entry.name) > 256 {continue}
			path := strings.to_lower(entry.name)
			defer delete(path)
			prefix :: "data\\cfgvehicles\\"
			if !strings.has_prefix(path, prefix) ||
			   !strings.has_suffix(path, ".jpg") ||
			   len(path) <= len(prefix) + 4 {continue}
			key := path[len(prefix):len(path) - 4]
			if key in previews.entries {continue}
			previews.entries[strings.clone(key)] = {archive, entry.offset, int(entry.stored_size)}
		}
	}
}

load_previews :: proc(addons: string) {
	destroy_previews()
	if addons == "" {return}
	index_previews(addons)
	root := os.dir(strings.trim_right(addons, "/\\"))
	if root == "" || root == "/" {return}
	siblings, _ := os.read_directory_by_path(root, 256, context.temp_allocator)
	for dir in siblings {
		if dir.type == .Directory && len(dir.name) < 128 {
			index_previews(fmt.tprintf("%s/%s/Addons", root, dir.name))
		}
	}
}

load_thumbnail :: proc(r: ^sdl.Renderer, source: Thumbnail_Source, slot: ^Thumbnail_Cache) {
	f, open_err := os.open(source.archive)
	if open_err != nil {return}
	defer os.close(f)
	bytes := make([]u8, source.length)
	defer delete(bytes)
	n, err := os.read_full_at(f, bytes, source.offset)
	if err != nil || n != source.length {return}
	header, problem := jpeg.load_from_bytes(bytes, {.do_not_decompress_image})
	if problem != nil {return}
	defer jpeg.destroy(header)
	w, h := header.width, header.height
	if w < 1 || h < 1 || w > 2048 || h > 2048 {return}
	img, invalid := jpeg.load_from_bytes(bytes, {.alpha_add_if_missing})
	if invalid != nil {return}
	defer jpeg.destroy(img)
	if img.width != w ||
	   img.height != h ||
	   img.channels != 4 ||
	   len(img.pixels) != 4 * w * h {return}
	texture := sdl.CreateTexture(r, .RGBA32, .STATIC, i32(w), i32(h))
	if texture == nil {return}
	if !sdl.UpdateTexture(texture, nil, raw_data(img.pixels), i32(w * 4)) {
		sdl.DestroyTexture(texture)
		return
	}
	sdl.SetTextureScaleMode(texture, .LINEAR)
	slot.texture = texture
	slot.w, slot.h = w, h
}

thumbnail :: proc(r: ^sdl.Renderer, class: string, box: Region, hover := false) -> bool {
	slot := &previews.slots[1 if hover else 0]
	if box.w <= 0 || box.h <= 0 || len(class) > 256 {return false}
	key := strings.to_lower(class, context.temp_allocator)
	if key != slot.selected {
		if slot.texture != nil {sdl.DestroyTexture(slot.texture); slot.texture = nil}
		delete(slot.selected)
		slot.selected = strings.clone(key)
		if src, found := previews.entries[key]; found {load_thumbnail(r, src, slot)}
	}
	if slot.texture == nil {return false}
	scale := min(f32(box.w) / f32(slot.w), f32(box.h) / f32(slot.h))
	w, h := f32(slot.w) * scale, f32(slot.h) * scale
	dst := sdl.FRect{f32(box.x) + (f32(box.w) - w) / 2, f32(box.y) + (f32(box.h) - h) / 2, w, h}
	return sdl.RenderTexture(r, slot.texture, nil, &dst)
}
