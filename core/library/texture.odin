// SPDX-License-Identifier: MPL-2.0
package library

import "../paa"
import "../pbo"
import le "core:encoding/endian"
import "core:os"

Max_Textures :: 65_536

// Skip tags without trusting a file-provided mip offset table. Keep the
// decoder's restrictions on channel swizzles, procedural tags and palettes.
first_mip :: proc(header: []byte) -> int {
	if len(header) < 11 || header[1] != 255 || (header[0] != 1 && header[0] != 5) {return -1}
	i := 2
	for i + 4 <= len(header) && string(header[i:i + 4]) == "GGAT" {
		if i + 12 > len(header) {return -1}
		tag := string(header[i + 4:i + 8])
		if tag == "ZIWS" || tag == "CORP" {return -1}
		i += 12 + int(pbo.little_u32(header[i + 8:]))
	}
	if i + 2 > len(header) || header[i] != 0 || header[i + 1] != 0 {return -1}
	return i + 2
}

read_record :: proc(file: ^os.File, record: Record, at: int, dst: []u8) -> bool {
	if at < 0 || at + len(dst) > record.size {return false}
	n, err := os.read_full_at(file, dst, record.offset + i64(at))
	return err == nil && n == len(dst)
}

// The caller owns the RGBA8 pixels. Read only the requested mip and its
// headers, skipping higher-resolution blocks without decompressing them.
read_texture :: proc(idx: ^Index, path: string, side: int) -> (paa.Image, bool) {
	if side < 4 || side > 512 {return {}, false}
	file, record := open_record(idx, path, ".paa")
	if file == nil {return {}, false}
	defer os.close(file)
	header: [1024]u8
	head := header[:min(len(header), record.size)]
	if !read_record(file, record, 0, head) {return {}, false}
	at := first_mip(head)
	if at < 0 {return {}, false}
	meta: [7]u8
	for _ in 0 ..< 16 {
		if at + 7 <=
		   len(
			   head,
		   ) {copy(meta[:], head[at:at + 7])} else if !read_record(file, record, at, meta[:]) {return {}, false}
		w := int(le.unchecked_get_u16le(meta[:]) & 0x7fff)
		h := int(le.unchecked_get_u16le(meta[2:]))
		length := int(meta[4]) | int(meta[5]) << 8 | int(meta[6]) << 16
		at += 7
		if w == 0 ||
		   h == 0 ||
		   w > 8192 ||
		   h > 8192 ||
		   length == 0 ||
		   at + length > record.size {return {}, false}
		if max(w, h) > side {at += length; continue}
		if length > 512 << 10 {return {}, false}
		// Adapt a standalone mip to the top-level PAA decoder.
		data := make([]u8, 11 + length)
		defer delete(data)
		copy(data[:2], head[:2])
		copy(data[4:11], meta[:])
		if !read_record(file, record, at, data[11:]) {return {}, false}
		img, err := paa.decode(data)
		return img, err == .None
	}
	return {}, false
}
