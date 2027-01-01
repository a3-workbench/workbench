// SPDX-License-Identifier: MPL-2.0
package sqf

import "core:fmt"
import "core:os"
import "core:strconv"
import "core:strings"
import "core:unicode/utf8"

Audience :: enum {
	Client,
	Server,
	All,
}
Block :: struct {
	kind:  Kind,
	value: string,
}

valid :: proc(b: Block) -> bool {
	if len(b.value) > 1024 || !utf8.valid_string(b.value) {return false}
	for c in b.value {if c < 32 || c == 127 {return false}}
	arg := library[b.kind].arg
	#partial switch arg {
	case .None:
		return b.value == ""
	case .Text:
		return true
	case .Sound, .Music, .Marker, .Variable:
		return len(strings.trim_space(b.value)) > 0 && len(b.value) <= 128
	}
	if b.value == "" ||
	   len(b.value) > 12 ||
	   b.value[0] == '.' ||
	   b.value[len(b.value) - 1] == '.' {return false}
	dot := false
	for ch in b.value {
		if ch == '.' && !dot {dot = true; continue}
		if ch < '0' || ch > '9' {return false}
	}
	n: int
	x, ok := strconv.parse_f64(b.value, &n)
	if !ok || n != len(b.value) {return false}
	#partial switch arg {
	case .Seconds:
		return x <= 86400
	case .Count:
		return x >= 1 && x <= 100 && !dot
	case .Players:
		return x >= 1 && x <= 1024 && !dot
	case .Hour:
		return x < 24
	case .Rate:
		return x >= 0.1 && x <= 120
	case .Unit:
		return x <= 1
	case .Degrees:
		return x <= 360
	}
	return false
}

statement :: proc(out: ^strings.Builder, b: Block) {
	spec := library[b.kind]
	strings.write_string(out, spec.before)
	if spec.arg == .Text ||
	   spec.arg == .Sound ||
	   spec.arg == .Music ||
	   spec.arg == .Variable ||
	   spec.arg == .Marker {
		strings.write_byte(out, '"')
		for ch in transmute([]u8)b.value {
			strings.write_byte(out, ch)
			if ch == '"' {strings.write_byte(out, ch)}
		}
		strings.write_byte(out, '"')
	} else {strings.write_string(out, b.value)}
	strings.write_string(out, spec.after)
}

starts_scope :: proc(k: Kind) -> bool {
	return k == .Repeat || library[k].category == .Conditions
}

Plan :: struct {
	depth:   [128]int,
	partner: [128]int,
	issue:   string,
	row:     int,
}

// Match structured blocks before writing anything. The single chain has
// explicit merge points. Loops never admit arbitrary expressions.
plan :: proc(blocks: []Block) -> (p: Plan) {
	if len(blocks) == 0 || len(blocks) > 128 {p.issue = "Add between 1 and 128 nodes."; return}
	stack: [12]int
	has_else: [12]bool
	depth := 0
	for b, i in blocks {
		p.row = i
		if !valid(b) {p.issue = "Check the value and its range."; return}
		p.depth[i] = depth
		switch {
		case starts_scope(b.kind):
			if depth >= len(stack) {p.issue = "Nesting limit reached."; return}
			if b.kind == .Repeat {
				for j in stack[:depth] {if blocks[j].kind == .Repeat {p.issue = "Nested loops are disabled."; return}}
			}
			stack[depth] = i
			has_else[depth] = false
			depth += 1
		case b.kind == .Else:
			if depth == 0 ||
			   has_else[depth - 1] ||
			   blocks[stack[depth - 1]].kind ==
				   .Repeat {p.issue = "Otherwise needs an open condition."; return}
			has_else[depth - 1] = true
			p.depth[i] = depth - 1
			p.partner[i] = stack[depth - 1]
		case b.kind == .End:
			if depth == 0 {p.issue = "End has no matching block."; return}
			depth -= 1
			p.depth[i] = depth
			p.partner[i] = stack[depth]
			p.partner[stack[depth]] = i
		}
	}
	if depth > 0 {p.row = stack[depth - 1]; p.issue = "Add End block to close the scope."}
	return
}

// Execute from a scheduled context such as execVM, which permits sleep.
generate :: proc(blocks: []Block, audience: Audience) -> (string, bool) {
	p := plan(blocks)
	if p.issue != "" {return "", false}
	out := strings.builder_make()
	switch audience {
	case .Client:
		strings.write_string(&out, "if (!hasInterface) exitWith {};\n")
	case .Server:
		strings.write_string(&out, "if (!isServer) exitWith {};\n")
	case .All:
	}
	for b, i in blocks {
		for _ in 0 ..< p.depth[i] {strings.write_string(&out, "    ")}
		statement(&out, b)
		strings.write_byte(&out, '\n')
	}
	return strings.to_string(out), true
}

// Restrict export to a new, named script alongside the open mission.
export_file :: proc(mission, filename: string, blocks: []Block, audience: Audience) -> bool {
	if len(filename) < 5 ||
	   len(filename) > 96 ||
	   !strings.has_suffix(filename, ".sqf") ||
	   !strings.equal_fold(os.ext(mission), ".sqm") ||
	   !os.is_file(mission) {return false}
	for c in filename[:len(filename) - 4] {
		if c != '-' &&
		   c != '_' &&
		   !(c >= 'a' && c <= 'z' || c >= 'A' && c <= 'Z' || c >= '0' && c <= '9') {return false}
	}
	data, ok := generate(blocks, audience)
	if !ok {return false}
	defer delete(data)
	dir := os.dir(mission)
	path := fmt.aprintf("%s/%s", "." if dir == "" else dir, filename)
	defer delete(path)
	f, err := os.open(path, {.Create, .Write, .Excl})
	if err != nil {return false}
	n, write_err := os.write_string(f, data)
	close_err := os.close(f)
	if n != len(data) || write_err != nil || close_err != nil {_ = os.remove(path); return false}
	return true
}
