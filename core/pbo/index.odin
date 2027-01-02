// SPDX-License-Identifier: MPL-2.0
package pbo

import "core:os"

INCOMPLETE_HEADER :: "incomplete or oversized PBO header"
INVALID_PROPERTIES :: "malformed PBO properties"
MAX_HEADER :: 16 * 1024 * 1024
MAX_ENTRIES :: 100_000
MAX_FIELD :: 4096
VERS :: 0x56657273
CPRS :: 0x43707273

Entry :: struct {
	name:          string,
	offset:        i64,
	stored_size:   u32,
	compressed:    bool,
	original_size: u32,
}

Index :: struct {
	entries:     [dynamic]Entry,
	has_trailer: bool,
	// Names borrow slices of this storage.
	storage:     []byte,
}

destroy :: proc(index: ^Index) {
	delete(index.entries)
	delete(index.storage)
	index^ = {}
}

cstring_field :: proc(bytes: []byte, cursor: ^int) -> (string, bool) {
	start := cursor^
	end := min(len(bytes), start + MAX_FIELD + 1)
	for pos := start; pos < end; pos += 1 {
		if bytes[pos] == 0 {
			cursor^ = pos + 1
			return string(bytes[start:pos]), true
		}
	}
	return "", false
}

safe_path :: proc(path: string) -> bool {
	valid, ascii := path_checks(path)
	return valid && ascii
}

@(private)
path_checks :: proc(path: string) -> (valid, ascii: bool) {
	ascii = true
	start := 0
	for i := 0; i <= len(path); i += 1 {
		if i == len(path) || path[i] == '/' || path[i] == '\\' {
			part := path[start:i]
			if part == "" || part == "." || part == ".." {return false, false}
			start = i + 1
		} else if path[i] < 32 || path[i] == 127 || path[i] == ':' {
			return false, false
		} else if path[i] >= 128 {
			ascii = false
		}
	}
	return true, ascii
}

skip_properties :: proc(bytes: []byte, cursor: ^int) -> bool {
	for {
		key, ok := cstring_field(bytes, cursor)
		if !ok {return false}
		if key == "" {return true}
		_, ok = cstring_field(bytes, cursor)
		if !ok {return false}
	}
}

little_u32 :: proc(bytes: []byte) -> u32 {
	return u32(bytes[0]) | u32(bytes[1]) << 8 | u32(bytes[2]) << 16 | u32(bytes[3]) << 24
}

parse_header :: proc(index: ^Index, file_size: i64, terrain := false) -> string {
	bytes := index.storage
	cursor := 0
	payload: i64
	records := 0
	for {
		first := cursor == 0
		name, ok := cstring_field(bytes, &cursor)
		if !ok || len(bytes) - cursor < 20 {return INCOMPLETE_HEADER}
		record := bytes[cursor:cursor + 20]
		cursor += 20
		method := little_u32(record)
		if first && name == "" && method == VERS {
			for reserved in record[4:] {
				if reserved != 0 {return "invalid PBO properties record"}
			}
			if !skip_properties(bytes, &cursor) {return INVALID_PROPERTIES}
			continue
		}
		if name == "" {
			for value in record {
				if value != 0 {return "invalid PBO terminator"}
			}
			break
		}
		valid, ascii := path_checks(name)
		if !valid || (!ascii && !terrain) {return "unsupported or unsafe PBO path"}
		if method != 0 && method != CPRS {return "unsupported PBO packing method"}
		records += 1
		if records > MAX_ENTRIES {return "too many PBO entries"}
		size := little_u32(record[16:])
		if ascii {append(&index.entries, Entry{name, payload, size, method == CPRS, little_u32(record[4:])})}
		payload += i64(size)
	}
	// The entry limit bounds the total even for maximum 32-bit sizes.
	remaining := file_size - i64(cursor) - payload
	if remaining < 0 {return "truncated PBO payload"}
	if remaining != 0 && remaining != 21 {return "unexpected PBO trailer length"}
	index.has_trailer = remaining == 21
	for &entry in index.entries {
		entry.offset += i64(cursor)
	}
	return ""
}

// The caller owns the returned index on success. No payload is decompressed.
open :: proc(path: string) -> (index: Index, error: string) {
	return read_index(path, false)
}

// Legacy addons can include unrelated files named in a local code page.
// Omit those records from the terrain index while validating every record
// and counting its size and offset. No non-ASCII name is exposed as a path.
open_terrain :: proc(path: string) -> (Index, string) {
	return read_index(path, true)
}

@(private)
read_index :: proc(path: string, terrain: bool) -> (index: Index, error: string) {
	if !os.is_file(path) {return {}, "expected a regular file"}
	file, open_err := os.open(path)
	if open_err != nil {return {}, "cannot open archive"}
	defer os.close(file)
	size, size_err := os.file_size(file)
	if size_err != nil || size < 21 {return {}, "missing PBO header"}
	// Most archives need only a few KiB. Grow on partial records, rebuilding
	// borrowed name slices after the buffer moves.
	limit := int(min(size, MAX_HEADER))
	for length := min(limit, 64 * 1024);; length = min(limit, length * 4) {
		index.storage = make([]byte, length)
		count, read_err := os.read_full_at(file, index.storage, 0)
		if read_err != nil || count != length {
			destroy(&index)
			return {}, "cannot read archive"
		}
		error = parse_header(&index, size, terrain)
		if length == limit || (error != INCOMPLETE_HEADER && error != INVALID_PROPERTIES) {break}
		destroy(&index)
	}
	if error == "" && index.has_trailer {
		marker: [1]byte
		n, err := os.read_at(file, marker[:], size - 21)
		if n != 1 || err != nil || marker[0] != 0 {error = "invalid PBO trailer"}
	}
	if error != "" {
		destroy(&index)
		return {}, error
	}
	return index, ""
}
