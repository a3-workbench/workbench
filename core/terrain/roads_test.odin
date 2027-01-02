// SPDX-License-Identifier: MPL-2.0
package terrain

import "core:testing"

@(test)
road_records :: proc(t: ^testing.T) {
	roads: Roads
	defer destroy_roads(&roads)
	road_styles(&roads, "class Road0002\n{\nwidth = 7.5;\nmainStrTex = \"track.paa\";\n};")
	testing.expect(t, roads.types[2].width == 7.5 && roads.types[2].texture == "track.paa")
	// A single PolyLine with two disjoint parts. Never connect across parts.
	body: [116]u8
	body[0], body[36], body[40], body[48] = 3, 2, 4, 2
	// The first segment runs 0 to 2 m. The second runs 4 to 8 m.
	body[75] = 0x40
	body[90], body[91] = 0x10, 0x40
	body[106], body[107] = 0x20, 0x40
	testing.expect(t, road_parts(&roads, body[:], 2, 0))
	testing.expect(t, len(roads.links) == 2)
	if len(roads.links) == 2 {
		testing.expect(t, roads.links[0].length == 2 && roads.links[1].length == 4)
		testing.expect(t, roads.links[1].start == 0)
	}
	for i in 0 ..< len(body) {testing.expect(t, !road_parts(&roads, body[:i], 2, 0))}
	body[48] = 255
	testing.expect(t, !road_parts(&roads, body[:], 2, 0))
	body[48] = 2
	body[58], body[59] = 0xf8, 0x7f
	testing.expect(t, !road_parts(&roads, body[:], 2, 0))
}

@(test)
road_attributes :: proc(t: ^testing.T) {
	db: [68]u8
	db[8], db[10] = 65, 3
	db[32], db[33], db[48] = 'I', 'D', 2
	db[64], db[65], db[66], db[67] = 13, ' ', ' ', '2'
	rows, stride, offset, width := road_field(db[:])
	testing.expect(t, len(rows) == 3 && stride == 3 && offset == 1 && width == 2)
	db[48] = 8
	bad, _, _, _ := road_field(db[:])
	testing.expect(t, len(bad) == 0)
}
