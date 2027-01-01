// SPDX-License-Identifier: MPL-2.0
package dialog

import "core:fmt"
import "core:os"
import "core:strings"
import "core:testing"

@(test)
layout_roundtrip :: proc(t: ^testing.T) {
	doc: Layout
	add(&doc, .Label)
	add(&doc, .Button)
	add(&doc, .Edit)
	w := &doc.items[1]
	testing.expect(t, set_label(w, "Take 50%"))
	move(w, 72, 42)
	testing.expect_value(t, w.x, 60)
	resize(w, 55, 5)
	testing.expect_value(t, w.h, 4)
	data := serialize(&doc)
	defer delete(data)
	decoded, ok := decode(data)
	testing.expect(t, ok && decoded == doc)
	hpp := export_hpp(&doc)
	defer delete(hpp)
	testing.expect(t, strings.contains(hpp, "class Control1001 : RscButton {\n"))
	testing.expect(t, !strings.contains(hpp, "%!("))
	testing.expect(t, strings.contains(hpp, "text = \"Take 50%\";"))
	testing.expect(t, strings.contains(hpp, "safeZoneX + safeZoneW * 60 / 80"))
}

@(test)
undo_redo :: proc(t: ^testing.T) {
	doc: Layout
	history: History
	defer destroy(&history)
	for _ in 0 ..< 48 {
		before := doc
		add(&doc, .Label)
		remember(&history, &before, &doc)
	}
	testing.expect_value(t, add(&doc, .Edit), -1)
	testing.expect_value(t, len(history.past), 32)
	testing.expect(t, restore(&history, &doc))
	testing.expect_value(t, doc.count, 47)
	testing.expect(t, restore(&history, &doc, true))
	testing.expect_value(t, doc.count, 48)
	remove(&doc, 1)
	testing.expect_value(t, doc.items[1].id, 1002)
}

@(test)
reject_bad_layout :: proc(t: ^testing.T) {
	row :: "0\t1000\t1\t2\t30\t3\tLabel\n"
	cases := []string {
		"",
		Header + "\n" + row + row,
		Header + "\n2\t1000\t0\t0\t81\t4\tX\n",
		Header + "\n8\t1000\t1\t1\t4\t4\tX\n",
	}
	for source in cases {
		_, ok := decode(source)
		testing.expect(t, !ok)
	}
	w: Widget
	testing.expect(t, !set_label(&w, "bad\";"))
}

@(test)
protect_existing_files :: proc(t: ^testing.T) {
	dir, err := os.mkdir_temp("", "dialog-*", context.allocator)
	testing.expect(t, err == nil)
	if err != nil {return}
	defer delete(dir)
	defer _ = os.remove_all(dir)
	path := fmt.tprintf("%s/ui.a3dialog", dir)
	hpp := fmt.tprintf("%s/ui.hpp", dir)
	doc: Layout
	add(&doc, .Button)
	testing.expect(t, save(path, &doc, nil))
	testing.expect(t, !save(path, &doc, nil))
	previous := doc
	add(&doc, .Edit)
	testing.expect(t, save(path, &doc, &previous))
	testing.expect(t, !save(path, &previous, &previous))
	read, ok := load(path)
	testing.expect(t, ok && read == doc)
	testing.expect(t, export_file(hpp, &doc))
	testing.expect(t, !export_file(hpp, &previous))
}
