// SPDX-License-Identifier: MPL-2.0
package mesh

import le "core:encoding/endian"
import "core:testing"

@(test)
editable_quad :: proc(t: ^testing.T) {
	data: [190]byte
	copy(data[:], transmute([]byte)string("MLOD"))
	le.put_u32(data[4:], .Little, 257)
	le.put_u32(data[8:], .Little, 1)
	copy(data[12:], transmute([]byte)string("P3DM"))
	for word, i in ([6]u32{28, 256, 4, 1, 1, 0}) {le.put_u32(data[16 + 4 * i:], .Little, word)}
	for p, i in ([4]Point{{0, 0, 0}, {2, 0, 0}, {2, 1, 0}, {0, 1, 0}}) {
		for value, j in p {le.put_u32(data[40 + 16 * i + 4 * j:], .Little, transmute(u32)value)}
	}
	data[116] = 4
	for i in 0 ..< 4 {data[120 + 16 * i] = u8(i)}
	footer := string("TAGG\x01#EndOfFile#\x00\x00\x00\x00\x00\x00\x00\x80\x3f")
	full := make([]byte, 190 + len(footer))
	defer delete(full)
	copy(full, data[:190])
	copy(full[190:], transmute([]byte)footer)
	m, ok := parse_mlod(full)
	defer destroy(&m)
	testing.expect(t, ok && len(m.faces) == 2 && m.vertices[1].x == 2)
	testing.expect(t, fit_preview(&m) && m.size == Point{2, 1, 0} && m.vertices[1].x == 0.5)
	for i in 0 ..< len(full) {
		truncated, valid := parse_mlod(full[:i])
		destroy(&truncated)
		testing.expect(t, !valid)
	}
	full[120] = 4
	bad, valid := parse_mlod(full)
	defer destroy(&bad)
	testing.expect(t, !valid)
}
