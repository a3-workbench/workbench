// SPDX-License-Identifier: MPL-2.0
package toolchain

import "core:fmt"
import "core:os"
import "core:strings"

HEMTT :: "hemtt.exe" when ODIN_OS == .Windows else "hemtt"

find_hemtt :: proc() -> string {return find_tool(HEMTT)}

valid_workspace :: proc(path: string) -> bool {
	if path == "" || strings.contains(path, "\x00") || !os.is_dir(path) {return false}
	return os.is_file(fmt.tprintf("%s/.hemtt/project.toml", path))
}

run :: proc(tool, action, path: string) -> (status: int, message: string) {
	if action != "format" &&
	   action != "check" &&
	   action != "build" {return 2, "expected format, check or build"}
	if !valid_workspace(path) {return 2, "expected a directory containing .hemtt/project.toml"}
	if tool == "" {return 127, "install HEMTT beside a3wb or on PATH"}
	if !os.is_absolute_path(tool) || strings.contains(tool, "\x00") || !os.is_file(tool) {
		return 126, "invalid HEMTT executable"
	}
	return run_child({tool, action}, path, "HEMTT")
}
