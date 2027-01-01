// SPDX-License-Identifier: MPL-2.0
package mission

import "core:fmt"
import "core:strconv"
import "core:strings"

Intel_Text :: struct {
	raw:              Intel_Values,
	tokens:           [11]Token,
	end, mission_end: int,
}

intel_property :: proc(p: ^Parser, name: string) -> bool {
	i := intel_key(name)
	if i < 0 {return false}
	l := p.intel
	expect(p, "=")
	if p.err != .None {return true}
	if l.tokens[i].text != "" {p.err = .Duplicate; return true}
	value, ok := number(p.token.text)
	if !ok {p.err = .Syntax; return true}
	l.tokens[i] = p.token
	l.raw[i] = value
	advance(p)
	expect(p, ";")
	return true
}

intel_layout :: proc(source: string) -> (Intel_Text, bool) {
	if len(source) > POSITION_DOCUMENT_LIMIT {return {}, false}
	l := Intel_Text {
		raw = Intel_Defaults,
	}
	entities: [dynamic]Entity
	defer delete(entities)
	_, err := parse(source, -1, &entities, intel = &l)
	_, valid := intel_settings(l.raw)
	return l, err == .None && valid && l.mission_end != 0
}

read_intel :: proc(source: string) -> (Intel, bool) {
	l, valid := intel_layout(source)
	if !valid {return {}, false}
	return intel_settings(l.raw)
}

// Splice only changed numeric tokens. Comments, unrelated metadata and
// existing formatting are copied byte for byte.
with_intel :: proc(source: string, settings: Intel) -> (string, bool) {
	if !intel_valid(settings) {return "", false}
	l, valid := intel_layout(source)
	if !valid {return "", false}
	values := intel_changes(l.raw, settings)
	if values == l.raw {return strings.clone(source), true}
	b := strings.builder_make(0, len(source) + 256)
	cursor := 0
	buf: [64]u8
	for {
		next := -1
		for token, i in l.tokens {
			if values[i] == l.raw[i] || token.text == "" || token.start < cursor {continue}
			if next < 0 || token.start < l.tokens[next].start {next = i}
		}
		if next < 0 {break}
		token := l.tokens[next]
		strings.write_string(&b, source[cursor:token.start])
		text, _ := strconv.write_float(buf[:], values[next], 'g', -1, 64, {})
		strings.write_string(&b, text)
		cursor = token.start + len(token.text)
	}
	at := l.end if l.end != 0 else l.mission_end
	strings.write_string(&b, source[cursor:at])
	if l.end == 0 {strings.write_string(&b, "class Intel {")}
	for key, i in Intel_Keys {value := values[i]
		if value == l.raw[i] || l.tokens[i].text != "" {continue}
		text, _ := strconv.write_float(buf[:], value, 'g', -1, 64, {})
		fmt.sbprintf(&b, "\n\t\t%s=%s;", key, text)
	}
	if l.end == 0 {strings.write_string(&b, "\n\t};\n")}
	strings.write_string(&b, source[at:])
	result := strings.to_string(b)
	check, ok := read_intel(result)
	if !ok || check != settings {strings.builder_destroy(&b); return "", false}
	return result, true
}
