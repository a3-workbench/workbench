// SPDX-License-Identifier: MPL-2.0
package toolchain

import "core:testing"

@(test)
bounded_output :: proc(t: ^testing.T) {
	j: Job
	defer destroy_job(&j)
	collect(&j, transmute([]u8)string("hello\x1b["))
	collect(&j, transmute([]u8)string("33m!\x1b[0m\r\n"))
	testing.expect_value(t, string(j.log[:]), "hello!\n")
	data: [8192]u8
	for &v in data {v = 'a'}
	for _ in 0 ..< 40 {collect(&j, data[:])}
	testing.expect(t, j.truncated && len(j.log) <= LOG_LIMIT)
	testing.expect(t, !start(&j, "", "launch", ".") && !j.running)
}
