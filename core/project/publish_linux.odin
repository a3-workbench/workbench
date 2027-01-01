// SPDX-License-Identifier: MPL-2.0
package project

import "core:strings"
import "core:sys/linux"

// Publish the staging directory in one operation. A separate existence check
// would race with another writer and could replace an existing empty folder.
@(private)
publish :: proc(stage, target: string) -> bool {
	from := strings.clone_to_cstring(stage, context.temp_allocator)
	to := strings.clone_to_cstring(target, context.temp_allocator)
	return linux.renameat2(linux.AT_FDCWD, from, linux.AT_FDCWD, to, {.NOREPLACE}) == .NONE
}
