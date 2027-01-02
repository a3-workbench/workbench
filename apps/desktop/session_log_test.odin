// SPDX-License-Identifier: MPL-2.0
package main

import "core:os"
import "core:testing"

@(test)
session_log_roundtrip :: proc(t: ^testing.T) {
	root, err := os.make_directory_temp("", "log-test-", context.temp_allocator)
	if err != nil {testing.expect(t, false); return}
	defer os.remove_all(root)
	p := start_log(root)
	record_log({.Info, "Started", 1, false})
	record_log({.Error, "Imported RPT", 2, true})
	record_log({.Error, "Bad\npath", 3, false})
	close_log()
	data, ok := os.read_entire_file(p, context.allocator)
	defer delete(data)
	testing.expect(t, ok == nil && string(data) == "1 ms [Info] Started\n3 ms [Error] Bad path\n")
	q := start_log(root)
	close_log()
	testing.expect(t, q != "" && q != p)
}
