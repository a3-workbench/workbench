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
