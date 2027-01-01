// SPDX-License-Identifier: MPL-2.0
package main

import "core:fmt"
import "core:os"
import "core:testing"

@(test)
save_preferences_only_when_changed :: proc(t: ^testing.T) {
	root, err := os.make_directory_temp("", "settings-", context.temp_allocator)
	testing.expect(t, err == nil)
	if err != nil {return}
	defer os.remove_all(root)
	path := fmt.tprintf("%s/prefs", root)
	data := [2]u8{2, 3}
	testing.expect(t, save_changed(path, data[:]))
	before, _ := os.stat(path, context.temp_allocator)
	testing.expect(t, save_changed(path, data[:]))
	after, _ := os.stat(path, context.temp_allocator)
	testing.expect(t, before.modification_time == after.modification_time)
	testing.expect(t, save_changed(path, nil))
}
