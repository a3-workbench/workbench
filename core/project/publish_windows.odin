// SPDX-License-Identifier: MPL-2.0
package project

import win "core:sys/windows"

// Publish the staging directory in one operation. A separate existence check
// would race with another writer and could replace an existing empty folder.
@(private)
publish :: proc(stage, target: string) -> bool {
	from := win.utf8_to_wstring_alloc(stage)
	to := win.utf8_to_wstring_alloc(target)
	return from != nil && to != nil && bool(win.MoveFileExW(from, to, 0))
}
