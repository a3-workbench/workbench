// SPDX-License-Identifier: MPL-2.0
package scene

import "../mission"
import "../rap"

connections :: proc(source: string) -> ([dynamic]mission.Link, bool) {
	t: mission.Link_Table
	ok: bool
	if is_binary(source) {
		meta: rap.Link_Layout
		l := rap.Layout {
			links = &meta,
		}
		defer delete(meta.spans)
		defer delete(l.refs)
		defer delete(l.ids)
		t, ok = rap.binary_links(source, &l)
	} else {t, ok = mission.text_links(source)}
	if !ok {delete(t.rows); return nil, false}
	return t.rows, true
}

with_connections :: proc(source: string, rows: []mission.Link) -> (string, bool) {
	if len(source) > 32 << 20 || len(rows) > 100_000 {return "", false}
	points, err := read(source)
	defer delete(points)
	if err != .None {return "", false}
	ids: map[int]bool
	defer delete(ids)
	for p in points {if p.id >= 0 {ids[p.id] = true}}
	for row in rows {
		if row.id < 0 && (!ids[row.a] || !ids[row.b]) {return "", false}
	}
	out := rap.with_links(source, rows) if is_binary(source) else mission.with_links(source, rows)
	if out == "" {return "", false}
	check, ok := connections(out)
	defer delete(check)
	if !ok || len(check) != len(rows) {delete(out); return "", false}
	for row, i in rows {
		after := check[i]
		if row.id < 0 {after.id = row.id}
		if after != row {delete(out); return "", false}
	}
	return out, true
}
