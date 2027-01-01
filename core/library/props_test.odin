// SPDX-License-Identifier: MPL-2.0
package library

import "core:os"
import "core:strings"
import "core:testing"

@(test)
catalogue_models :: proc(t: ^testing.T) {
	testing.expect_value(t, len(prop_models), 18)
	for model in prop_models {
		path := prop_path(model.class)
		start := strings.last_index_byte(path, '\\') + 1
		testing.expect(
			t,
			strings.has_suffix(path, ".p3d") &&
			strings.equal_fold(path[start:len(path) - 4], model.class[5:]),
		)
	}
	testing.expect_value(
		t,
		prop_path("land_camping_light_f"),
		`a3\structures_f_epb\civ\camping\camping_light_f.p3d`,
	)
	testing.expect_value(t, prop_path("EmptyDetectorAreaR50"), "")
	testing.expect_value(t, prop_path("Land_Fake_F"), "")
	testing.expect_value(t, prop_path(""), "")
}

@(test)
installed_props :: proc(t: ^testing.T) {
	path := os.get_env("A3WB_TEST_ALTIS", context.temp_allocator)
	if path == "" {return}
	index := open(path)
	defer destroy(&index)
	for model in prop_models {
		bytes, ok := read_model(&index, prop_path(model.class))
		testing.expect(t, ok && len(bytes) > 8 && string(bytes[:4]) == "ODOL", model.class)
		delete(bytes)
	}
}
