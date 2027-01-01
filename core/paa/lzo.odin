// SPDX-License-Identifier: MPL-2.0
package paa

// Raw LZO1X version 0. Stream format described at https://docs.kernel.org/staging/lzo.html
// All lengths are bounded by the mip's output grid, including extended runs.
@(private)
run_length :: proc(input: ^[]u8, field, mask, base, limit: int) -> int {
	if field != 0 {return base + field}
	total := mask + base
	for len(input^) > 0 && total < limit {
		n := int(input^[0])
		input^ = input^[1:]
		if n != 0 {return total + n}
		total += 255
	}
	return -1
}

@(private)
unpack_lzo1x :: proc(source, output: []u8) -> bool {
	return len(source) > 0 && unpack_stream(source, output) == len(source)
}

// A WRP can contain consecutive LZO1X streams. Return bytes consumed for
// one exact-sized output, or zero for a malformed or incomplete stream.
unpack_stream :: proc(source, output: []u8) -> int {
	input := source
	written, state := 0, 0
	for len(input) > 0 {
		op := int(input[0])
		input = input[1:]
		left := len(output) - written
		// A first literal run has a dedicated encoding. Later short opcodes
		// depend on how many literal bytes followed the preceding match.
		if written == 0 && op > 17 || op < 16 && state == 0 {
			count := op - 17
			if op < 16 {count = run_length(&input, op, 15, 3, left)}
			if count < 1 || count > left || count > len(input) {return 0}
			copy(output[written:], input[:count])
			input = input[count:]
			written += count
			state = min(count, 4)
			continue
		}

		distance, count := 0, 0
		if op >= 16 && op < 64 {
			mask := op < 32 ? 7 : 31
			count = run_length(&input, op & mask, mask, 2, left)
			if len(input) < 2 {return 0}
			pair := le16(input)
			input = input[2:]
			state = pair & 3
			distance = 1 + (pair >> 2)
			if op < 32 {
				distance += 16383 + ((op & 8) << 11)
				if distance == 16384 {
					if op != 17 || pair != 0 || left != 0 {return 0}
					return len(source) - len(input)
				}
			}
		} else {
			if len(input) == 0 {return 0}
			high := int(input[0])
			input = input[1:]
			if op >= 64 {
				count = (op >> 5) + 1
				distance = 1 + ((op >> 2) & 7) + 8 * high
			} else {
				count = state == 4 ? 3 : 2
				distance = (state == 4 ? 2049 : 1) + (op >> 2) + 4 * high
			}
			state = op & 3
		}
		if count < 2 || count > left || distance > written {return 0}
		if state > left - count || state > len(input) {return 0}
		// Overlapping copies repeat the pattern as the output grows.
		for i in 0 ..< count {
			output[written + i] = output[written + i - distance]
		}
		written += count
		copy(output[written:], input[:state])
		written += state
		input = input[state:]
	}
	return 0
}
