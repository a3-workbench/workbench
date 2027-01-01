// SPDX-License-Identifier: MPL-2.0
package main

import "core:strings"
import "core:testing"

@(test)
script_sequence_edits :: proc(t: ^testing.T) {
	s: Script_View
	defer {
		for block in s.blocks {delete(block.value)}
		delete(s.blocks)
		delete(s.source)
		delete(s.editor.editor.data)
		delete(s.name.editor.data)
	}
	script_add(&s, .Hint)
	attribute_edit(&s.editor, "Checkpoint")
	script_edit(&s)
	script_add(&s, .Wait)
	attribute_edit(&s.editor, "not a number")
	script_edit(&s)
	testing.expect(t, s.source == "" && s.message != "")
	s.editor.editor.mark = 0
	attribute_edit(&s.editor, "2.5")
	script_edit(&s)
	script_reorder(&s, -1)
	testing.expect(t, strings.contains(s.source, "sleep 2.5;\nhint \"Checkpoint\";"))
	script_reorder(&s, 0)
	testing.expect(t, len(s.blocks) == 1 && !strings.contains(s.source, "sleep"))
	script_reorder(&s, 0)
	testing.expect(t, len(s.blocks) == 0 && s.source == "")
}

@(test)
graph_connections :: proc(t: ^testing.T) {
	s: Script_View
	defer {
		for block in s.blocks {delete(block.value)}
		delete(s.blocks)
		delete(s.source)
		delete(s.editor.editor.data)
	}
	g := script_layout(1440, 900)
	script_add(&s, .Hint)
	script_add(&s, .Wait)
	script_add(&s, .Fade_In)
	a := node_rect(&s, g, 0)
	begin_graph(&s, g, a.x + 8, a.y + 8, false)
	drag_graph(&s, g, a.x + 28, a.y + 18)
	testing.expect(t, s.graph.offsets[0] == [2]int{20, 10})
	b := node_rect(&s, g, 0)
	begin_graph(&s, g, b.x + b.w - 27, b.y + b.h, false)
	testing.expect(t, s.graph.drag == .Wire)
	c := node_rect(&s, g, 2)
	connect_node(&s, g, c.x + 12, c.y + 12)
	testing.expect(t, s.blocks[1].kind == .Fade_In && s.blocks[2].kind == .Wait)
	testing.expect(t, strings.contains(s.source, "BLACK IN\", 2];\nsleep 1;"))
	start := entry_node(&s, g)
	begin_graph(&s, g, start.x + start.w - 27, start.y + start.h, false)
	connect_node(&s, g, c.x + 12, c.y + 12)
	testing.expect(t, s.blocks[0].kind == .Wait)
	begin_graph(&s, g, 120, 120, true)
	drag_graph(&s, g, 135, 130)
	testing.expect(t, s.graph.pan == [2]int{15, 10})
}

@(test)
condition_nodes :: proc(t: ^testing.T) {
	s: Script_View
	defer {
		for block in s.blocks {delete(block.value)}
		delete(s.blocks)
		delete(s.source)
		delete(s.editor.editor.data)
	}
	script_add(&s, .If_Server)
	script_add(&s, .Log)
	script_add(&s, .Else)
	script_add(&s, .Hint)
	testing.expect(t, len(s.blocks) == 5 && s.blocks[4].kind == .End && s.flow.partner[0] == 4)
	testing.expect(t, strings.contains(s.source, "} else {\n    hint "))
	script_add(&s, .Else)
	testing.expect(t, s.source == "" && s.flow.issue != "")
	script_reorder(&s, 0)
	testing.expect(t, s.source != "")
}
