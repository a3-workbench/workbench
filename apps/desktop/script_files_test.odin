// SPDX-License-Identifier: MPL-2.0
package main

import "core:fmt"
import "core:os"
import "core:testing"
import sdl "vendor:sdl3"

@(test)
graph_editor_reopen :: proc(t: ^testing.T) {
	dir, err := os.mkdir_temp("", "script-*", context.allocator)
	testing.expect(t, err == nil)
	if err != nil {return}
	defer delete(dir)
	defer _ = os.remove_all(dir)
	v := Preview {
		path = fmt.tprintf("%s/mission.sqm", dir),
	}
	testing.expect(t, os.write_entire_file(v.path, []u8{1}) == nil)
	s: Script_View
	defer release_script(&s)
	script_input(&s.name.editor, "alert.sqf")
	script_add(&s, .Log)
	s.audience = .Server
	s.graph.entry = {10, -24}
	s.graph.pan = {100, 400}
	s.graph.offsets[0] = {-70, 130}
	script_key(
		&v,
		&s,
		{scancode = .S, mod = sdl.KMOD_CTRL | sdl.KMOD_SHIFT},
		script_layout(1024, 768),
	)
	testing.expect(t, !s.dirty)
	path := fmt.tprintf("%s/alert.a3graph", dir)
	script_add(&s, .Hint)
	testing.expect(t, !replace_graph(&v, &s, path) && len(s.blocks) == 2 && s.dirty)
	save_script_graph(&v, &s)
	testing.expect(t, !replace_graph(&v, &s, v.path) && len(s.blocks) == 2)
	testing.expect(t, replace_graph(&v, &s, path))
	testing.expect(t, s.visible && !s.dirty && len(s.blocks) == 1 && s.audience == .Server)
	testing.expect(t, s.graph.entry == [2]int{10, -24} && s.graph.pan == [2]int{100, 400})
	testing.expect(t, s.graph.offsets[0] == [2]int{-70, 130})
	testing.expect(t, string(s.name.editor.data[:]) == "alert.sqf")
}
