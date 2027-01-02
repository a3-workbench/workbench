// SPDX-License-Identifier: MPL-2.0
package mcp

import "../project"
import "core:encoding/json"
import "core:fmt"
import "core:os"
import "core:strings"
import "core:unicode/utf8"

safe :: proc(path: string) -> bool {
	if path == "" || len(path) > 1024 {return false}
	for c in path {if c < 32 || c == '\\' || c == ':' {return false}}
	for part in strings.split(path, "/", context.temp_allocator) {
		if part == "" ||
		   part[0] == '.' && part != ".hemtt" ||
		   strings.has_suffix(part, " ") ||
		   strings.has_suffix(part, ".") {return false}
	}
	return true
}

supported :: proc(path: string) -> bool {
	for ext in ([]string{".sqf", ".hpp", ".cpp", ".ext", ".cfg", ".toml", ".txt", ".md", ".csv", ".xml", ".rvmat", ".json", ".sqfcfg"}) {
		if len(path) > len(ext) &&
		   strings.equal_fold(path[len(path) - len(ext):], ext) {return true}
	}
	return false
}

read :: proc(s: ^Server, path: string, sqm: bool) -> (string, bool) {
	if !safe(path) || !os.is_file(path, s.dir) {return "", false}
	if sqm {
		if len(path) < 5 || !strings.equal_fold(path[len(path) - 4:], ".sqm") {return "", false}
	} else if !supported(path) {return "", false}
	f, err := os.open(path, vfs = s.dir)
	if err != nil {return "", false}
	defer os.close(f)
	size, problem := os.file_size(f)
	limit := 32 << 20 if sqm else 2 << 20
	if problem != nil || size < 0 || size > i64(limit) {return "", false}
	if size == 0 {return "", !sqm}
	data := make([]u8, int(size))
	n, e := os.read_full(f, data)
	if e != nil ||
	   n != len(data) ||
	   !sqm && (!utf8.valid_string(string(data)) || strings.index_byte(string(data), 0) >= 0) {
		delete(data)
		return "", false
	}
	return string(data), true
}

write :: proc(s: ^Server, path, source: string, sqm: bool) -> (string, bool) {
	if !s.writable || !safe(path) {return "Write denied", true}
	if sqm {
		if !strings.has_suffix(path, ".sqm") ||
		   len(source) > 32 << 20 {return "Expected new .sqm path", true}
	} else if !supported(path) ||
	   strings.index_byte(source, 0) >= 0 ||
	   len(source) > 2 << 20 {return "Invalid text or output path", true}
	f, err := os.open(path, {.Write, .Create, .Excl}, vfs = s.dir)
	if err != nil {return "Use a new file in an existing workspace folder", true}
	n, problem := os.write(f, transmute([]u8)source)
	end := os.close(f)
	if n != len(source) ||
	   problem != nil ||
	   end != nil {return "Write failed. Check the partial output.", true}
	return fmt.tprintf("Created %s (%d bytes)", path, n), false
}

directory :: proc(s: ^Server, path: string, offset, limit: int) -> (string, bool) {
	if path != "" && !safe(path) {return "Expected a relative directory", true}
	dir := path if path != "" else "."
	files, err := os.read_directory_by_path(dir, 4096, context.temp_allocator, s.dir)
	if err != nil && err != .EOF {return "Cannot list workspace", true}
	page := make([dynamic]string, 0, limit, context.temp_allocator)
	total := 0
	for f in files {
		if !safe(f.name) || !utf8.valid_string(f.name) {continue}
		if f.type != .Directory && f.type != .Regular {continue}
		if total >= offset && len(page) < limit {
			append(&page, join({f.name, "/"}) if f.type == .Directory else f.name)
		}
		total += 1
	}
	return encode(struct {
			entries: []string,
			total:   int,
		}{page[:], total}), false
}

lines :: proc(s: ^Server, a: json.Object, offset, limit: int) -> (string, bool) {
	source, ok := read(s, text(a, "path"), false)
	if !ok {return "Cannot read workspace source text", true}
	defer delete(source)
	b: strings.Builder
	strings.builder_init(&b, context.temp_allocator)
	numbered := 0
	count := 0
	needle := text(a, "contains")
	cursor := source
	for line in strings.split_lines_iterator(&cursor) {
		numbered += 1
		if numbered <= offset || needle != "" && !strings.contains(line, needle) {continue}
		fmt.sbprintf(&b, "%d %s\n", numbered, short(line, 360))
		count += 1
		if count >= limit || strings.builder_len(b) >= 8000 {break}
	}
	if count == 0 {return "No matching lines", false}
	return strings.to_string(b), false
}

short :: proc(line: string, n: int) -> string {
	if len(line) <= n {return line}
	stop := n
	for stop > 0 && (line[stop] & 192) == 128 {stop -= 1}
	return join({line[:stop], "..."})
}

write_text :: proc(s: ^Server, a: json.Object) -> (string, bool) {
	out, body := text(a, "output"), text(a, "text")
	if !("path" in a) && !("find" in a) {return write(s, out, body, false)}
	find := text(a, "find")
	if find == "" {return "Provide one exact match", true}
	source, ok := read(s, text(a, "path"), false)
	if !ok {return "Cannot open source", true}
	defer delete(source)
	i := strings.index(source, find)
	if i < 0 || strings.contains(source[i + 1:], find) {return "Expected one unique match", true}
	return write(s, out, join({source[:i], body, source[i + len(find):]}), false)
}

scaffold :: proc(s: ^Server, a: json.Object) -> (string, bool) {
	if !s.writable {return "Read-only workspace", true}
	kind: project.Kind
	switch text(a, "kind") {
	case "mission":
		kind = .Mission
	case "mod":
		kind = .Mod
	case "terrain":
		kind = .Terrain
	case:
		return "Expected mission, mod or terrain", true
	}
	name := text(a, "name")
	if "world" in a && kind != .Mission {return "Only missions accept a world ID", true}
	world := world_id(a)
	_, issue := project.create(kind, name, s.root, world)
	if issue != "" {return issue, true}
	return project.folder(kind, name, world), false
}
