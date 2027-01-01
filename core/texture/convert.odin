// SPDX-License-Identifier: MPL-2.0
package texture

import "../input"
import "../paa"
import "../toolchain"
import "core:image/png"
import "core:os"
import "core:strings"

load :: proc(path: string) -> (paa.Image, string) {
	data, ok := input.read(path, 128 << 20)
	if !ok {return {}, "cannot read input (128 MiB limit)"}
	defer delete(data)
	if strings.has_suffix(strings.to_lower(path, context.temp_allocator), ".png") {
		decoded, valid := load_png(data)
		if !valid {return {}, "expected a valid 8-bit PNG within the texture size limits"}
		return decoded, ""
	}
	decoded, err := paa.decode(data)
	if err != .None {return {}, "expected a supported DXT1 or DXT5 PAA or an 8-bit PNG"}
	return decoded, ""
}

write_new :: proc(path: string, data: []u8) -> string {
	file, err := os.open(path, {.Write, .Create, .Excl})
	if err != nil {return "choose a new, writable output file"}
	n, write_err := os.write(file, data)
	close_err := os.close(file)
	if n != len(data) ||
	   write_err != nil ||
	   close_err != nil {return "incomplete output, check free space"}
	return ""
}

encode_paa :: proc(dest: string, encoded: []u8, w, h: int) -> string {
	tool := toolchain.find_hemtt()
	if tool == "" {return "install HEMTT next to a3wb or on PATH"}
	root, err := os.make_directory_temp("", "a3wb-texture-", context.temp_allocator)
	if err != nil {return "could not create temporary directory"}
	defer os.remove_all(root)
	source, _ := os.join_path({root, "source.png"}, context.temp_allocator)
	result, _ := os.join_path({root, "result.paa"}, context.temp_allocator)
	if os.write_entire_file(source, encoded) != nil {return "cannot stage texture"}
	status, message := toolchain.run_child(
		{tool, "utils", "paa", "convert", "source.png", "result.paa"},
		root,
		"HEMTT",
	)
	if message != "" {return message}
	if status != 0 {return "HEMTT conversion failed"}
	data, ok := input.read(result, 128 << 20)
	if !ok {return "HEMTT produced no readable texture"}
	defer delete(data)
	preview, decode_err := paa.decode(data)
	if decode_err != .None {return "could not validate generated PAA"}
	defer delete(preview.pixels)
	if preview.width != w || preview.height != h {return "unexpected converted texture size"}
	return write_new(dest, data)
}

convert :: proc(source, dest: string, options: Edit) -> string {
	suffix := strings.to_lower(dest, context.temp_allocator)
	as_paa := strings.has_suffix(suffix, ".paa")
	if !as_paa && !strings.has_suffix(suffix, ".png") {return "choose a .png or .paa output"}
	if os.is_file(dest) {return "output already exists"}
	src, message := load(source)
	if message != "" {return message}
	defer delete(src.pixels)
	result, ok := edit(src, options)
	if !ok {return "invalid texture dimensions"}
	defer delete(result.pixels)
	w, h := result.width, result.height
	if as_paa && (w < 4 || h < 4 || (w & (w - 1)) != 0 || (h & (h - 1)) != 0) {
		return "PAA dimensions must each be powers of two and at least 4"
	}
	encoded: [dynamic]u8
	defer delete(encoded)
	if png.save_to_buffer(&encoded, &result) != nil {return "could not encode PNG"}
	if as_paa {return encode_paa(dest, encoded[:], w, h)}
	return write_new(dest, encoded[:])
}
