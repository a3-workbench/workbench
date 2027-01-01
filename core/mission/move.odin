// SPDX-License-Identifier: MPL-2.0
package mission

import "core:strconv"
import "core:strings"

// The caller owns the returned string on success. Position is [east, elevation, north].
move_waypoint :: proc(source: string, id: int, position: [3]f64) -> (string, Error) {
	tokens, err := parse(source, id)
	if err != .None {return "", err}
	if tokens[0].text == "" {return "", .Not_Found}
	replacements: [3]string
	buffers: [3][64]u8
	for token, i in tokens {
		old, _ := number(token.text)
		if old == position[i] {continue}
		text, ok := strconv.write_float(buffers[i][:], position[i], 'g', -1, 64, {})
		v, valid := number(text)
		if !ok || !valid || v != position[i] {return "", .Invalid_Position}
		replacements[i] = text
	}
	builder := strings.builder_make(0, len(source) + 192)
	offset := 0
	for token, i in tokens {
		if replacements[i] == "" {continue}
		strings.write_string(&builder, source[offset:token.start])
		strings.write_string(&builder, replacements[i])
		offset = token.start + len(token.text)
	}
	strings.write_string(&builder, source[offset:])
	return strings.to_string(builder), .None
}
