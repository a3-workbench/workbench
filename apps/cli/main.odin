// SPDX-License-Identifier: MPL-2.0
package main

import "core:fmt"
import "core:os"
import "../../core/workspace"

main :: proc() {
	if len(os.args) == 3 && os.args[1] == "inspect" {
		kind := workspace.detect(os.args[2])
		fmt.println(kind)
		if kind == .Unknown {os.exit(1)}
		return
	}
	fmt.println("Usage: a3wb inspect <directory>")
	if len(os.args) != 2 || os.args[1] != "--help" {os.exit(2)}
}
