// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/sqf"
import "core:fmt"
import "core:os"

run_graph :: proc(path: string) -> int {
	g, loaded := sqf.load_graph(path)
	if !loaded {
		fmt.eprintln("a3wb: cannot read a supported .a3graph file")
		return 1
	}
	defer sqf.destroy_graph(&g)
	source, ok := sqf.generate(g.blocks[:], g.audience)
	if !ok {
		p := sqf.plan(g.blocks[:])
		if len(g.blocks) == 0 {
			fmt.eprintln("a3wb:", p.issue)
		} else {
			fmt.eprintf("a3wb: node %d: %s\n", p.row + 1, p.issue)
		}
		return 1
	}
	defer delete(source)
	n, err := os.write_string(os.stdout, source)
	if err != nil || n != len(source) {
		fmt.eprintln("a3wb: could not write the complete script")
		return 1
	}
	return 0
}
