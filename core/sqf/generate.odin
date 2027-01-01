// SPDX-License-Identifier: MPL-2.0
package sqf

import "core:fmt"
import "core:os"
import "core:strconv"
import "core:strings"
import "core:unicode/utf8"

Kind :: enum {
	Hint,
	Chat,
	Log,
	Wait,
	Fade_Out,
	Fade_In,
	Hour,
	Overcast,
	Rain,
	Fog,
}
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
	if b.kind == .Hint || b.kind == .Chat || b.kind == .Log {return true}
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
	switch b.kind {
	case .Wait, .Fade_Out, .Fade_In:
		return x <= 86400
	case .Hour:
		return x < 24
	case .Overcast, .Rain, .Fog:
		return x <= 1
	case .Hint, .Chat, .Log:
		return false
	}
	return false
}

// Only literal data enters the script. Never evaluate or interpolate a user
// expression. SQF represents an embedded quotation mark by doubling it.
statement :: proc(out: ^strings.Builder, b: Block) {
	text := b.value
	switch b.kind {
	case .Hint, .Chat, .Log:
		cmd := "hint"
		if b.kind == .Chat {cmd = "systemChat"}
		if b.kind == .Log {cmd = "diag_log"}
		fmt.sbprintf(out, "%s \"", cmd)
		for ch in transmute([]u8)text {
			strings.write_byte(out, ch)
			if ch == '"' {strings.write_byte(out, ch)}
		}
		strings.write_string(out, "\";")
	case .Wait:
		fmt.sbprintf(out, "sleep %s;", text)
	case .Fade_Out:
		fmt.sbprintf(out, `cutText ["", "BLACK OUT", %s];`, text)
	case .Fade_In:
		fmt.sbprintf(out, `cutText ["", "BLACK IN", %s];`, text)
	case .Hour:
		fmt.sbprintf(out, "skipTime (%s - dayTime);", text)
	case .Overcast:
		fmt.sbprintf(out, "0 setOvercast %s;", text)
	case .Rain:
		fmt.sbprintf(out, "0 setRain %s;", text)
	case .Fog:
		fmt.sbprintf(out, "0 setFog %s;", text)
	}
}

// Execute from a scheduled context such as execVM, which permits sleep.
generate :: proc(blocks: []Block, audience: Audience) -> (string, bool) {
	if len(blocks) == 0 || len(blocks) > 128 {return "", false}
	for b in blocks {if !valid(b) {return "", false}}
	out := strings.builder_make()
	switch audience {
	case .Client:
		strings.write_string(&out, "if (!hasInterface) exitWith {};\n")
	case .Server:
		strings.write_string(&out, "if (!isServer) exitWith {};\n")
	case .All:
	}
	for b in blocks {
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
