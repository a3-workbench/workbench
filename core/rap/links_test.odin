// SPDX-License-Identifier: MPL-2.0
package rap

import "../mission"
import "core:strings"
import "core:testing"

@(test)
binary_link_roundtrip :: proc(t: ^testing.T) {
	out := with_links(PROP_NESTED, []mission.Link{{-1, 7, 5, true}})
	defer delete(out)
	meta: Link_Layout
	defer delete(meta.spans)
	l := Layout {
		links = &meta,
	}
	defer release_layout(&l)
	table, ok := binary_links(out, &l)
	defer delete(table.rows)
	testing.expect(t, ok && len(table.rows) == 1 && table.rows[0] == mission.Link{0, 7, 5, true})
	trimmed := with_links(out, nil)
	defer delete(trimmed)
	testing.expect(t, strings.contains(trimmed, "note\x00untouched"))
	restored := with_links(trimmed, []mission.Link{{-1, 5, 7, true}})
	defer delete(restored)
	testing.expect(t, strings.contains(restored, "linkID\x00\x01\x00\x00\x00"))
}
