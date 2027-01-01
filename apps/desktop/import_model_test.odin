// SPDX-License-Identifier: MPL-2.0
package main

import "core:fmt"
import "core:os"
import "core:testing"

@(test)
import_new_path :: proc(t: ^testing.T) {
	root, err := os.make_directory_temp("", "workbench-import-", context.temp_allocator)
	testing.expect(t, err == nil)
	if err != nil {return}
	defer os.remove_all(root)
	source := fmt.tprintf("%s/vehicle.FBX", root)
	target := import_output(source)
	defer delete(target)
	testing.expect_value(t, target, fmt.tprintf("%s/vehicle.p3d", root))
	testing.expect(t, os.write_entire_file(target, "existing") == nil)
	copy_path := import_output(fmt.tprintf("%s/vehicle.obj", root))
	defer delete(copy_path)
	testing.expect_value(t, copy_path, fmt.tprintf("%s/vehicle-1.p3d", root))
	testing.expect_value(t, import_output("vehicle.p3d"), "")
	data, read_err := os.read_entire_file(target, context.temp_allocator)
	testing.expect(t, read_err == nil && string(data) == "existing")
}
