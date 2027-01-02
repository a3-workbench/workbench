// SPDX-License-Identifier: MPL-2.0
package mcp

import "core:encoding/json"
import "core:fmt"
import "core:os"
import "core:strings"
import "core:testing"

@(private)
world_call :: proc(s: ^Server, name, args: string) -> (string, bool) {
	d, found := lookup(s, name)
	if !found {return "Disabled", true}
	data, err := json.parse(args, .JSON, true, context.temp_allocator)
	if err != nil {return "Invalid test data", true}
	a := data.(json.Object)
	return call(s, d, a)
}

@(test)
world_maps :: proc(t: ^testing.T) {
	root, err := os.make_directory_temp("", "map-index-", context.temp_allocator)
	if err != nil {testing.expect(t, false); return}
	defer os.remove_all(root)
	s: Server
	defer destroy(&s)
	_, enabled := lookup(&s, "map")
	testing.expect(t, !enabled)
	s.addons = root
	testing.expect(t, strings.contains(tools(&s), `"world":{"type":"string"}`))
	grid :: "8WVR\x02\x00\x00\x00\x02\x00\x00\x00\x02\x00\x00\x00\x02\x00\x00\x00\x00\x00\x20\x41"
	for name, i in ([]string{"Altis", "Demo_1"}) {
		data: [40]u8
		copy(data[:], grid)
		data[38] = 128
		data[39] = u8(63 + i)
		testing.expect(
			t,
			os.write_entire_file(fmt.tprintf("%s/%s.wrp", root, name), data[:]) == nil,
		)
	}
	for id, i in ([]string{"Altis", "Demo_1", "Altis"}) {
		args :=
			`{"east":12,"north":12}` if i != 1 else `{"east":10,"north":19.999,"world":"Demo_1"}`
		result, failed := world_call(&s, "map", args)
		testing.expect(
			t,
			!failed && s.world_id == id && strings.contains(result, `"scenery_available":false`),
		)
		raw, issue := json.parse(result, .JSON, true, context.temp_allocator)
		if issue != nil {testing.expect(t, false); return}
		testing.expect(t, number(raw.(json.Object), "height") == (4 if i == 1 else 1))
	}
	for args in ([]string{`{"east":0,"north":0,"world":""}`, `{"east":0,"north":0,"world":"../Other"}`, `{"east":0,"north":0,"world":"Missing"}`, `{"east":0,"north":0,"extra":"/tmp"}`, `{"east":20,"north":0}`, `{"east":0,"north":-1}`}) {
		_, failed := world_call(&s, "map", args)
		testing.expect(t, failed)
	}
}

@(test)
world_scaffold :: proc(t: ^testing.T) {
	root, err := os.make_directory_temp("", "map-project-", context.temp_allocator)
	if err != nil {testing.expect(t, false); return}
	defer os.remove_all(root)
	s := Server {
		root     = root,
		writable = true,
	}
	defer destroy(&s)
	folder, failed := world_call(
		&s,
		"create_project",
		`{"kind":"mission","name":"Patrol","world":"Demo_1"}`,
	)
	testing.expect(
		t,
		!failed &&
		folder == "Patrol.Demo_1" &&
		os.is_file(fmt.tprintf("%s/%s/mission.sqm", root, folder)),
	)
	for args in ([]string{`{"kind":"mission","name":"Patrol","world":"../escape"}`, `{"kind":"mission","name":"Patrol","world":"Demo_1"}`, `{"kind":"mod","name":"Patrol","world":"Altis"}`}) {
		_, rejected := world_call(&s, "create_project", args)
		testing.expect(t, rejected)
	}
}

@(test)
world_installed :: proc(t: ^testing.T) {
	root := os.get_env("A3WB_TEST_WORLDS", context.temp_allocator)
	if root == "" {return}
	s := Server {
		addons = root,
	}
	defer destroy(&s)
	names := os.get_env("A3WB_TEST_WORLD_NAMES", context.temp_allocator)
	if names == "" {names = "Altis Stratis Tanoa Malden"}
	for id in strings.fields(names, context.temp_allocator) {
		result, failed := world_call(
			&s,
			"map",
			join({`{"world":`, encode(id), `,"east":0,"north":0,"limit":3}`}),
		)
		if failed {fmt.eprintln(id, result)}
		testing.expect(t, !failed && s.world_id == id && strings.contains(result, `"height"`))
	}
}
