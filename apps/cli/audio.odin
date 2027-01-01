// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/audio"
import "core:fmt"
import "core:strconv"

run_audio :: proc(args: []string) -> int {
	if len(args) == 1 && args[0] == "--help" {
		fmt.println(
			"Usage: a3wb audio <source.wav> <new.wav|new.ogg> [--start-ms N] [--end-ms N] [--mono] [--normalize] [--gain-db N]",
		)
		fmt.println(
			"PCM16 mono or stereo. End is exclusive. Integer gain from -96 to +24 follows peak normalization. Ogg requires FFmpeg with libvorbis.",
		)
		return 0
	}
	if len(args) < 2 {fmt.eprintln("See a3wb audio --help."); return 2}
	edit: audio.Edit
	for i := 2; i < len(args); i += 1 {
		key := args[i]
		switch key {
		case "--mono":
			edit.mono = true
		case "--normalize":
			edit.normalize = true
		case "--start-ms", "--end-ms", "--gain-db":
			i += 1
			if i >= len(args) {fmt.eprintln("Missing value for", key); return 2}
			n: int
			value, ok := strconv.parse_int(args[i], 10, &n)
			if !ok || n != len(args[i]) {fmt.eprintln("Expected integer for", key); return 2}
			switch key {
			case "--start-ms":
				edit.start_ms = value
			case "--end-ms":
				if value <= 0 {fmt.eprintln("End must be positive."); return 2}
				edit.end_ms = value
			case "--gain-db":
				edit.gain_db = value
			}
		case:
			fmt.eprintln("Unknown audio option:", key); return 2
		}
	}
	if msg := audio.convert(args[0], args[1], edit);
	   msg != "" {fmt.eprintln("a3wb:", msg); return 1}
	return 0
}
