// SPDX-License-Identifier: MPL-2.0
package mcp

import "core:strings"
import "core:testing"

@(test)
readonly :: proc(t: ^testing.T) {
	s: Server
	defer destroy(&s)
	testing.expect(t, !strings.contains(tools(&s), "write_text"))
	testing.expect(t, !strings.contains(tools(&s), "classes"))
	testing.expect(t, handle(&s, `{"jsonrpc":"2.0","method":"notifications/initialized"}`) == "")
	rejected := handle(
		&s,
		`{"jsonrpc":"2.0","id":7,"method":"tools/call","params":{"name":"create_project","arguments":{"name":"Oops","kind":"mod"}}}`,
	)
	testing.expect(t, strings.contains(rejected, "-32602"))
	for line in ([]string{"{", "[]", "null", "{}"}) {testing.expect(t, strings.contains(handle(&s, line), "error"))}
}

@(test)
paths :: proc(t: ^testing.T) {
	for path in ([]string{"", "../outside.sqf", "/tmp/foo.cpp", "a/../b.sqf", `C:\escape.sqf`, ".git/config", "a//b.hpp", "file.sqf:alternate"}) {
		testing.expect(t, !safe(path))
	}
	testing.expect(t, safe("Test.Altis/description.ext"))
	testing.expect(t, safe(".hemtt/project.toml"))
	testing.expect(t, !supported("hidden.biprivatekey"))
}

@(test)
bounded_requests :: proc(t: ^testing.T) {
	testing.expect(t, bounded_depth(`{"text":"\"[[[}{{}{{{"}`))
	testing.expect(
		t,
		!bounded_depth(`[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[0]]]]]]]]]]]]]]]]]]]]]]]]]]]]]]]]]`),
	)
	s: Server
	defer destroy(&s)
	_, allowed := lookup(&s, "edit_waypoint")
	testing.expect(t, !allowed)
	testing.expect(t, strings.contains(tools(&s), "attributes"))
}
