// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/texture"
import "core:fmt"
import "core:strconv"

texture_number :: proc(text: string, max_value: int) -> (int, bool) {
	consumed: int
	n, ok := strconv.parse_int(text, 10, &consumed)
	return n, ok && consumed == len(text) && n >= 0 && n <= max_value
}

texture_options :: proc(args: []string) -> (texture.Edit, bool) {
	result: texture.Edit
	for i := 0; i < len(args); i += 1 {
		switch args[i] {
		case "--flip-x":
			result.flip_x = true
		case "--flip-y":
			result.flip_y = true
		case "--alpha":
			if i + 1 >= len(args) {return {}, false}
			alpha, ok := texture_number(args[i + 1], 255)
			if !ok {return {}, false}
			result.alpha = u8(alpha)
			i += 1
		case "--resize":
			if i + 2 >= len(args) {return {}, false}
			w, ok_w := texture_number(args[i + 1], 8192)
			h, ok_h := texture_number(args[i + 2], 8192)
			if !ok_w || !ok_h || !texture.valid_size(w, h) {return {}, false}
			result.width, result.height = w, h
			i += 2
		case:
			return {}, false
		}
	}
	return result, true
}

run_texture :: proc(args: []string) -> int {
	usage :: "Usage: a3wb texture <input> <new.png|new.paa> [--flip-x] [--flip-y] [--resize WIDTH HEIGHT] [--alpha 0..255]"
	if len(args) == 1 && args[0] == "--help" {fmt.println(usage); return 0}
	if len(args) < 2 {fmt.eprintln(usage); return 2}
	options, ok := texture_options(args[2:])
	if !ok {fmt.eprintln(usage); return 2}
	if message := texture.convert(args[0], args[1], options); message != "" {
		fmt.eprintln("a3wb texture:", message)
		return 1
	}
	return 0
}
