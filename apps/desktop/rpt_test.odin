// SPDX-License-Identifier: MPL-2.0
package main

import "core:os"
import "core:strings"
import "core:testing"
import sdl "vendor:sdl3"

// Simulate an interval without sleeping. Only this test owns the console
// and its selected report, and the fixture is inside a temporary directory.
rpt_tick :: proc() {
	rpt.last_poll = sdl.GetTicks() - 250
	poll_rpt()
}

rpt_fixture :: proc(t: ^testing.T, path, contents: string) {
	testing.expect(t, os.write_entire_file(path, transmute([]u8)contents) == nil)
}

@(test)
report_session :: proc(t: ^testing.T) {
	dir, err := os.make_directory_temp("", "workbench-rpt-", context.temp_allocator)
	testing.expect(t, err == nil)
	if err != nil {return}
	defer os.remove_all(dir)
	defer clear_messages()
	defer stop_rpt()
	path, _ := os.join_path({dir, "fake.RPT"}, context.temp_allocator)
	testing.expect(t, !rpt_path("output.rpt.old"))
	first :: "10:00:00 Mission started\r\n10:00:02 Warning Message: bad config\r\n10:00:04 Err"
	rpt_fixture(t, path, first)
	testing.expect(t, open_rpt(path))
	testing.expect(t, rpt_active() && console.visible && rpt.warnings == 1 && rpt.errors == 0)
	before := console.total
	rpt_tick()
	testing.expect_value(t, before, console.total)
	second ::
		first +
		"or in expression <_foo>\nError position: <_foo>\nError Undefined variable in expression\nFile init.sqf, line 24\nDone\n"
	rpt_fixture(t, path, second)
	rpt_tick()
	testing.expect_value(t, console.total, before + 5)
	testing.expect_value(t, rpt.errors, 4)
	testing.expect_value(t, console.lines[console.total - 1].level, Level.Info)
	console.filter = 3
	select_console_line(0)
	testing.expect_value(t, console.lines[console.focus - 1].message, "File init.sqf, line 24")
	start, end := console_context()
	testing.expect_value(t, console.lines[start].message, "10:00:04 Error in expression <_foo>")
	testing.expect_value(t, end, console.total)
	// Append fewer than 64 bytes twice to exercise the rolling boundary.
	rpt_fixture(t, path, second + "ok\n")
	rpt_tick()
	rpt_fixture(t, path, second + "ok\nextended\n")
	rpt_tick()
	testing.expect_value(t, console.total, before + 7)
	rpt_fixture(t, path, "short\n")
	rpt_tick()
	testing.expect_value(t, console.lines[console.total - 1].message, "short")
	rpt_fixture(t, path, "other\n")
	rpt_tick()
	testing.expect_value(t, console.lines[console.total - 1].message, "other")
	rpt_fixture(t, path, "other\npartial")
	rpt_tick()
	stop_rpt()
	testing.expect(t, !rpt_active())
	testing.expect_value(t, console.lines[console.total - 1].message, "partial")
	data, read_err := os.read_entire_file(path, context.allocator)
	defer delete(data)
	testing.expect(t, read_err == nil && string(data) == "other\npartial")
	rpt_limits(t, path)
}

rpt_limits :: proc(t: ^testing.T, path: string) {
	clear_messages()
	data := make([]u8, RPT_Chunk * 2)
	defer delete(data)
	for &b in data {b = 'X'}
	data[len(data) - 3] = '\n'
	data[len(data) - 1] = '\n'
	rpt_fixture(t, path, string(data))
	testing.expect(t, open_rpt(path))
	testing.expect_value(t, console.total, 2)
	testing.expect_value(t, console.lines[1].message, "X")
	consume_rpt(data[:5000])
	flush_rpt()
	testing.expect_value(t, len(console.lines[2].message), 2048)
	testing.expect(t, strings.has_suffix(console.lines[2].message, "..."))
	console.focus = 2
	for _ in 0 ..< 530 {consume_rpt([]u8{'o', 'k', '\n'})}
	testing.expect_value(t, console.focus, 0)
	testing.expect_value(t, len(console.lines), 512)
	testing.expect(t, os.remove(path) == nil)
	rpt_tick()
	testing.expect(t, !rpt_active())
}
