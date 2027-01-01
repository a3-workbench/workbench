// SPDX-License-Identifier: MPL-2.0
package terrain

import "core:os"
import "core:testing"

@(test)
world_strings :: proc(t: ^testing.T) {
	source := "\x01\x00\x00\x00tex\x00\x00\x01\x00\x00\x00box.p3d\x00\x00\x00\x00\x00"
	for n in 0 ..= len(source) {
		w: World
		defer destroy_world(&w)
		data := transmute([]u8)source[:n]
		err := world_names(&w, &data)
		if n < len(source) {
			testing.expect(t, err != "")
		} else {
			testing.expect(
				t,
				err == "" && len(w.models) == 1 && w.models[0] == "box.p3d" && len(data) == 0,
			)
		}
	}
}

@(test)
world_records :: proc(t: ^testing.T) {
	raw: [61]u8
	data := raw[1:]
	data[0] = 7
	data[46], data[47] = 128, 63
	for i in 0 ..< 4 {
		w := World {
			models = make([]string, 1),
		}
		defer destroy_world(&w)
		switch i {
		case 0:
			err := world_instances(&w, data)
			testing.expect(
				t,
				err == "" &&
				len(w.objects) == 1 &&
				w.objects[0].id == 7 &&
				w.objects[0].transform[3].x == 1,
			)
		case 1:
			testing.expect(t, world_instances(&w, data[:59]) != "")
		case 2:
			data[4] = 1
			testing.expect(t, world_instances(&w, data) != "")
		case 3:
			data[4] = 0
			data[46], data[47] = 192, 127
			testing.expect(t, world_instances(&w, data) != "")
		}
	}
}

// Opt in to the local Altis regression with a read-only Addons directory.
@(test)
installed_world :: proc(t: ^testing.T) {
	path := os.get_env("A3WB_TEST_ALTIS", context.temp_allocator)
	if path == "" {return}
	w, err := load_objects(path)
	defer destroy_world(&w)
	testing.expect_value(t, err, "")
	testing.expect_value(t, len(w.models), 963)
	testing.expect_value(t, len(w.objects), 1779908)
	if len(w.models) != 963 || len(w.objects) != 1779908 {return}
	obj := w.objects[889954]
	testing.expect_value(t, w.models[obj.model], `a3\structures_f\walls\mound01_8m_f.p3d`)
	testing.expect_value(t, obj.id, 1468767)
	testing.expect(
		t,
		abs(obj.transform[3].x - 6058.28) < 0.01 && abs(obj.transform[3].z - 19140.045) < 0.01,
	)
	testing.expect(
		t,
		abs(obj.transform[1].y - 1) < 0.001 && abs(obj.transform[0].z - 0.30259842) < 0.001,
	)
}
