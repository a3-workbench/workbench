// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/toolchain"
import "core:fmt"

run_hemtt :: proc(action, path: string) -> int {
	status, message := toolchain.run(toolchain.find_hemtt(), action, path)
	if message != "" {fmt.eprintln("a3wb:", message)}
	return status
}
