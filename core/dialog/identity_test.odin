// SPDX-License-Identifier: MPL-2.0
package dialog

import "core:fmt"
import "core:os"
import "core:strings"
import "core:testing"

@(test)
named_layout :: proc(t: ^testing.T) {
	legacy :: "A3WB-DIALOG 1\n1\t1000\t4\t3\t20\t4\tConfirm\n"
	doc, ok := decode(legacy)
	testing.expect(t, ok)
	testing.expect_value(t, display_name(&doc), Default_Name)
	testing.expect_value(t, display_id(&doc), Default_IDD)
	unchanged := serialize(&doc)
	defer delete(unchanged)
	testing.expect_value(t, unchanged, legacy)
	testing.expect(t, set_display_name(&doc, "Operations_Panel2"))
	testing.expect(t, set_display_id(&doc, "234567"))
	testing.expect(t, set_control_id(&doc, 0, "99999"))
	testing.expect_value(t, add(&doc, .Label), 1)
	testing.expect_value(t, doc.items[1].id, 1000)
	saved := serialize(&doc)
	defer delete(saved)
	loaded, valid := decode(saved)
	testing.expect(t, valid && loaded == doc)
	hpp := export_hpp(&loaded)
	defer delete(hpp)
	testing.expect(t, strings.contains(hpp, "class Operations_Panel2 {\n    idd = 234567;"))
	testing.expect(t, strings.contains(hpp, "class Control99999 : RscButton"))
	testing.expect(t, strings.contains(hpp, "idc = 99999;"))
	testing.expect(t, !strings.contains(hpp, "%!("))
}

@(test)
reject_conflicting_controls :: proc(t: ^testing.T) {
	doc: Layout
	add(&doc, .Label)
	add(&doc, .Edit)
	before := doc
	for name in ([]string{"", "1test", "contains spaces", "break;", "Class", "RscText", "abc\tdef"}) {
		testing.expect(t, !set_display_name(&doc, name))
	}
	for invalid in ([]string{"0", "-1", "0x11", "1000000000", "1;", ""}) {
		testing.expect(t, !set_display_id(&doc, invalid))
	}
	testing.expect(t, !set_control_id(&doc, 1, "1000"))
	testing.expect(t, !set_control_id(&doc, 1, "999"))
	testing.expect(t, doc == before)
	doc.items[1].id = doc.items[0].id
	testing.expect(t, validation_error(&doc) != "")
	testing.expect_value(t, export_hpp(&doc), "")
	testing.expect_value(t, serialize(&doc), "")
	for source in ([]string{"A3WB-DIALOG 2\tDisplay\t0\n", "A3WB-DIALOG 2\tBad;\t12\n", "A3WB-DIALOG 2\tNoID\n"}) {
		_, valid := decode(source)
		testing.expect(t, !valid)
	}
}

@(test)
sibling_display_conflicts :: proc(t: ^testing.T) {
	dir, err := os.make_directory_temp("", "dialog-", context.temp_allocator)
	testing.expect(t, err == nil)
	if err != nil {return}
	defer os.remove_all(dir)
	doc: Layout
	add(&doc, .Button)
	testing.expect(t, save(fmt.tprintf("%s/one.a3dialog", dir), &doc, nil))
	testing.expect(t, save(fmt.tprintf("%s/two.a3dialog", dir), &doc, nil))
	path := fmt.tprintf("%s/two.hpp", dir)
	testing.expect(t, set_display_name(&doc, "a3wb_dialog"))
	testing.expect(t, set_display_id(&doc, "9050"))
	testing.expect(t, strings.contains(export_checked(path, &doc), "class"))
	testing.expect(t, set_display_name(&doc, "Second"))
	testing.expect(t, set_display_id(&doc, "7100"))
	testing.expect(t, strings.contains(export_checked(path, &doc), "ID"))
	testing.expect(t, !os.exists(path))
	testing.expect(t, set_display_id(&doc, "9050"))
	testing.expect(t, write_new(fmt.tprintf("%s/notes.a3dialog", dir), "invalid"))
	testing.expect(t, export_file(path, &doc))
}
