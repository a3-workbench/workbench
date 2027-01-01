// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/mcp"
import "core:fmt"
import "core:os"

run_mcp :: proc(args: []string) -> int {
	usage :: "Usage: a3wb mcp --root <directory> [--write] [--addons <Arma 3/Addons>]"
	s: mcp.Server
	for i := 0; i < len(args); i += 1 {
		switch args[i] {
		case "--help":
			fmt.println(usage); return 0
		case "--write":
			s.writable = true
		case "--root", "--addons":
			if i + 1 >= len(args) {fmt.eprintln(usage); return 2}
			if args[i] == "--root" {s.root = args[i + 1]} else {s.addons = args[i + 1]}
			i += 1
		case:
			fmt.eprintln(usage); return 2
		}
	}
	if s.root == "" || !os.is_dir(s.root) || s.addons != "" && !os.is_dir(s.addons) {
		fmt.eprintln(usage); return 2
	}
	dir, err := os.open(s.root)
	if err != nil {fmt.eprintln("Cannot open workspace."); return 1}
	defer os.close(dir)
	s.dir = dir
	defer mcp.destroy(&s)
	return mcp.serve(&s)
}
