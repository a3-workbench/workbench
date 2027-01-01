// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/publish"
import "core:fmt"

run_publish :: proc(args: []string) -> int {
	usage :: "a3wb publish <content-dir> <new.vdf> --title <title> --preview <image.png|image.jpg> [--id <workshop-id>]"
	if len(args) == 1 && args[0] == "--help" {
		fmt.println(usage)
		fmt.println(
			"Prepare a private Steam Workshop manifest locally. No upload. Omit --id for a new item.",
		)
		return 0
	}
	if len(args) != 6 && len(args) != 8 {fmt.eprintln(usage); return 2}
	title, preview, id := "", "", ""
	for i := 2; i < len(args); i += 2 {
		value := args[i + 1]
		if value == "" {fmt.eprintln(usage); return 2}
		switch args[i] {
		case "--title":
			if title != "" {return 2}
			title = value
		case "--preview":
			if preview != "" {return 2}
			preview = value
		case "--id":
			if id != "" {return 2}
			id = value
		case:
			fmt.eprintln(usage)
			return 2
		}
	}
	if title == "" || preview == "" {fmt.eprintln(usage); return 2}
	if err := publish.prepare(args[0], args[1], title, preview, id); err != "" {
		fmt.eprintln("a3wb:", err)
		return 1
	}
	fmt.println("Wrote private Workshop manifest", args[1], "(no upload)")
	return 0
}
