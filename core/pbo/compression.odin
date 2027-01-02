// SPDX-License-Identifier: MPL-2.0
package pbo

import "core:os"

// BI PBO LZSS uses a relative distance and an initial history of spaces.
// Verify the exact record boundary and the trailing sum of unpacked bytes.
@(private)
unpack_record :: proc(src, dst: []u8) -> bool {
	if len(src) < 5 || len(dst) == 0 {return false}
	end := len(src) - 4
	i, j := 0, 0
	sum: u32
	for j < len(dst) {
		if i >= end {return false}
		flags := src[i]
		i += 1
		for _ in 0 ..< 8 {
			if j == len(dst) {break}
			if i >= end {return false}
			if flags & 1 != 0 {
				dst[j] = src[i]
				sum += u32(src[i])
				i += 1
				j += 1
			} else {
				if end - i < 2 {return false}
				distance := int(src[i]) | (int(src[i + 1] & 0xf0) << 4)
				count := 3 + int(src[i + 1] & 15)
				i += 2
				if distance == 0 || count > len(dst) - j {return false}
				for _ in 0 ..< count {
					value := u8(32)
					if j >= distance {value = dst[j - distance]}
					dst[j] = value
					sum += u32(value)
					j += 1
				}
			}
			flags >>= 1
		}
	}
	return i == end && sum == little_u32(src[end:])
}

read_compressed :: proc(file: ^os.File, entry: Entry, limit: int) -> ([]u8, string) {
	size, stored := int(entry.original_size), int(entry.stored_size)
	if !entry.compressed ||
	   size < 1 ||
	   stored < 5 ||
	   size > limit ||
	   stored > limit ||
	   size > (stored - 4) * 9 {return nil, "invalid compressed record size"}
	src := make([]u8, stored)
	defer delete(src)
	n, err := os.read_full_at(file, src, entry.offset)
	if err != nil || n != stored {return nil, "truncated compressed record"}
	dst := make([]u8, size)
	if !unpack_record(src, dst) {delete(dst); return nil, "invalid PBO compression or checksum"}
	return dst, ""
}
