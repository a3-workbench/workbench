// SPDX-License-Identifier: MPL-2.0
package toolchain

import "core:fmt"
import "core:os"
import "core:testing"

@(test)
reject_implicit_tools :: proc(t: ^testing.T) {
	testing.expect(t, candidate("") == "")
	testing.expect(t, candidate(".") == "")
	testing.expect(t, candidate("tools") == "")
	testing.expect(t, candidate("/tmp\x00/tool") == "")
}

@(test)
reject_invalid_requests :: proc(t: ^testing.T) {
	status, _ := run("", "publish", ".")
	testing.expect(t, status == 2)
	testing.expect(t, !valid_workspace(""))
	testing.expect(t, !valid_workspace(".\x00/"))
	testing.expect(t, !valid_workspace("core/toolchain/hemtt.odin"))
}

when ODIN_OS == .Linux {
	@(test)
	delegate_to_tool :: proc(t: ^testing.T) {
		root, err := os.make_directory_temp("/tmp", "a3wb tool;", context.temp_allocator)
		testing.expect(t, err == nil)
		if err != nil {return}
		defer os.remove_all(root)
		config := fmt.tprintf("%s/.hemtt", root)
		testing.expect(t, os.make_directory(config) == nil)
		testing.expect(t, os.write_entire_file(fmt.tprintf("%s/project.toml", config), "") == nil)
		tool := fmt.tprintf("%s/hemtt", root)
		fixture := `#!/bin/sh
[ "$#" = 1 ] && [ -f .hemtt/project.toml ] || exit 3
case "$1" in
check) exit 0 ;;
build) exit 17 ;;
*) exit 4 ;;
esac
`
		testing.expect(
			t,
			os.write_entire_file(tool, fixture, os.Permissions_Default_Directory) == nil,
		)
		testing.expect(t, candidate(root) == tool)
		status, _ := run(tool, "check", root)
		testing.expect(t, status == 0)
		status, _ = run(tool, "build", root)
		testing.expect(t, status == 17)
		status, _ = run("", "build", root)
		testing.expect(t, status == 127)
		status, _ = run("./hemtt", "build", root)
		testing.expect(t, status == 126)
	}
}
