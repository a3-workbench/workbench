// SPDX-License-Identifier: MPL-2.0
package rap

@(private)
write_unit_group :: proc(dst: ^[dynamic]u8, base: int, p: Entity, side: string, id: int) {
	add_bytes(dst, "\x00\x05\x01\x00dataType\x00Group\x00\x01\x00side\x00")
	add_bytes(dst, side)
	add_bytes(dst, "\x00\x00Entities\x00")
	children := reserve_word(dst)
	add_bytes(dst, "\x00Attributes\x00")
	attrs := reserve_word(dst)
	add_bytes(dst, "\x01\x02id\x00")
	key := reserve_word(dst)
	put_word(dst^[:], key, id)
	group_end := reserve_word(dst)
	put_word(dst^[:], children, base + len(dst^))
	add_bytes(dst, "\x00\x02\x01\x02items\x00\x01\x00\x00\x00\x00Item0\x00")
	item := reserve_word(dst)
	children_end := reserve_word(dst)
	put_word(dst^[:], item, base + len(dst^))
	write_prop(dst, base, p)
	put_word(dst^[:], children_end, base + len(dst^))
	put_word(dst^[:], attrs, base + len(dst^))
	append(dst, 0, 0)
	attr_end := reserve_word(dst)
	put_word(dst^[:], attr_end, base + len(dst^))
	put_word(dst^[:], group_end, base + len(dst^))
}
