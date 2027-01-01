// SPDX-License-Identifier: MPL-2.0
package sqf

import "../input"
import "core:fmt"
import "core:os"
import "core:reflect"
import "core:strconv"
import "core:strings"
import "core:unicode/utf8"

// A graph may be an incomplete draft. Compilation still requires a valid
// execution plan. Files contain names and literal parameters, never code.
Graph :: struct {
	filename:   string,
	audience:   Audience,
	entry, pan: [2]int,
	offsets:    [128][2]int,
	blocks:     [dynamic]Block,
}

destroy_graph :: proc(g: ^Graph) {
	delete(g.filename)
	for block in g.blocks {delete(block.value)}
	delete(g.blocks)
	g^ = {}
}

@(private)
safe_name :: proc(filename: string) -> bool {
	if len(filename) < 5 ||
	   len(filename) > 96 ||
	   !strings.has_suffix(filename, ".sqf") {return false}
	stem := filename[:len(filename) - 4]
	for c in stem {
		if c != '-' &&
		   c != '_' &&
		   !(c >= 'a' && c <= 'z' || c >= 'A' && c <= 'Z' || c >= '0' && c <= '9') {return false}
	}
	for device in ([4]string{"CON", "PRN", "AUX", "NUL"}) {
		if strings.equal_fold(stem, device) {return false}
	}
	if len(stem) == 4 &&
	   stem[3] >= '0' &&
	   stem[3] <= '9' &&
	   (strings.equal_fold(stem[:3], "COM") || strings.equal_fold(stem[:3], "LPT")) {return false}
	return true
}

@(private)
graph_text :: proc(value: string) -> bool {
	if len(value) > 1024 || !utf8.valid_string(value) {return false}
	for ch in value {if ch < 32 || ch == 127 {return false}}
	return true
}

@(private)
graph_position :: proc(p: [2]int) -> bool {
	for n in p {if n < -65536 || n > 65536 {return false}}
	return true
}

// The final column is verbatim UTF-8, including spaces, quotes and backslashes.
// Requiring an exact row count and a final newline catches truncated writes.
encode_graph :: proc(g: ^Graph) -> (string, bool) {
	if !safe_name(g.filename) ||
	   !graph_position(g.entry) ||
	   !graph_position(g.pan) ||
	   len(g.blocks) > len(g.offsets) {return "", false}
	name, ok := reflect.enum_name_from_value(g.audience)
	if !ok {return "", false}
	b := strings.builder_make()
	fmt.sbprintf(
		&b,
		"A3GRAPH\t1\t%s\t%s\t%d\t%d\t%d\t%d\t%d\n",
		name,
		g.filename,
		g.entry.x,
		g.entry.y,
		g.pan.x,
		g.pan.y,
		len(g.blocks),
	)
	for block, i in g.blocks {
		kind, known := reflect.enum_name_from_value(block.kind)
		p := g.offsets[i]
		if !known || !graph_text(block.value) || !graph_position(p) {
			strings.builder_destroy(&b)
			return "", false
		}
		fmt.sbprintf(&b, "%s\t%d\t%d\t%s\n", kind, p.x, p.y, block.value)
	}
	return strings.to_string(b), true
}

@(private)
read_position :: proc(fields: []string) -> ([2]int, bool) {
	p: [2]int
	for &n, i in p {
		s := fields[i]
		if len(s) == 0 || len(s) > 6 {return {}, false}
		value, ok := strconv.parse_int(s, 10)
		if !ok || fmt.tprintf("%d", value) != s {return {}, false}
		n = value
	}
	return p, graph_position(p)
}

decode_graph :: proc(text: string) -> (Graph, bool) {
	if len(text) > 160 << 10 || !strings.has_suffix(text, "\n") {return {}, false}
	lines := strings.split_n(text, "\n", 131)
	defer delete(lines)
	if len(lines) < 2 || len(lines) > 130 {return {}, false}
	header := strings.split_n(strings.trim_suffix(lines[0], "\r"), "\t", 10)
	defer delete(header)
	if len(header) != 9 ||
	   header[0] != "A3GRAPH" ||
	   header[1] != "1" ||
	   !safe_name(header[3]) ||
	   header[8] != fmt.tprintf("%d", len(lines) - 2) {return {}, false}
	audience, ok := reflect.enum_from_name(Audience, header[2])
	entry, e := read_position(header[4:6])
	pan, p := read_position(header[6:8])
	if !ok || !e || !p {return {}, false}
	g := Graph {
		filename = strings.clone(header[3]),
		audience = audience,
		entry    = entry,
		pan      = pan,
	}
	complete := false
	defer if !complete {destroy_graph(&g)}
	for line, i in lines[1:len(lines) - 1] {
		fields := strings.split_n(strings.trim_suffix(line, "\r"), "\t", 5)
		defer delete(fields)
		if len(fields) != 4 || !graph_text(fields[3]) {return {}, false}
		kind, known := reflect.enum_from_name(Kind, fields[0])
		point, valid := read_position(fields[1:3])
		if !known || !valid {return {}, false}
		g.offsets[i] = point
		append(&g.blocks, Block{kind, strings.clone(fields[3])})
	}
	complete = true
	return g, true
}

load_graph :: proc(path: string) -> (Graph, bool) {
	if !strings.equal_fold(os.ext(path), ".a3graph") {return {}, false}
	data, ok := input.read(path, 160 << 10)
	if !ok {return {}, false}
	defer delete(data)
	return decode_graph(string(data))
}

// Save a new revision on every request. Exclusive creation protects existing
// files and symbolic links, including races between two open editors.
save_graph :: proc(mission: string, g: ^Graph) -> (string, bool) {
	if !strings.equal_fold(os.ext(mission), ".sqm") || !os.is_file(mission) {return "", false}
	text, ok := encode_graph(g)
	if !ok {return "", false}
	defer delete(text)
	dir := os.dir(mission)
	if dir == "" {dir = "."}
	stem := g.filename[:len(g.filename) - 4]
	for i in 1 ..= 999 {
		name := fmt.tprintf("%s-%d.a3graph", stem, i)
		if i == 1 {name = fmt.tprintf("%s.a3graph", stem)}
		path := fmt.tprintf("%s/%s", dir, name)
		f, err := os.open(path, {.Create, .Write, .Excl})
		if err == .Exist {continue}
		if err != nil {return "", false}
		n, status := os.write_string(f, text)
		closed := os.close(f)
		if n != len(text) || status != nil || closed != nil {_ = os.remove(path); return "", false}
		return strings.clone(name), true
	}
	return "", false
}
