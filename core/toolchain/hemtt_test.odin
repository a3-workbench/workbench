// SPDX-License-Identifier: MPL-2.0
package toolchain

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
