// SPDX-License-Identifier: MPL-2.0
package toolchain

import "core:fmt"
import "core:os"
import "core:strings"

HEMTT :: "hemtt.exe" when ODIN_OS == .Windows else "hemtt"

// Only consider explicit absolute directories. A bare executable name could
// resolve to a file in the caller's current directory on some platforms.
candidate :: proc(directory: string) -> string {
	if !os.is_absolute_path(directory) || strings.contains(directory, "\x00") {return ""}
	path, err := os.join_path({directory, HEMTT}, context.temp_allocator)
	if err != nil || !os.is_file(path) {return ""}
	return path
}

find_hemtt :: proc() -> string {
	app, err := os.get_executable_directory(context.temp_allocator)
	if err == nil {
		if path := candidate(app); path != "" {return path}
	}
	env := os.get_env("PATH", context.temp_allocator)
	dirs, split_err := os.split_path_list(env, context.temp_allocator)
	if split_err != nil {return ""}
	for dir in dirs {
		if path := candidate(dir); path != "" {return path}
	}
	return ""
}

valid_workspace :: proc(path: string) -> bool {
	if path == "" || strings.contains(path, "\x00") || !os.is_dir(path) {return false}
	return os.is_file(fmt.tprintf("%s/.hemtt/project.toml", path))
}

run :: proc(tool, action, path: string) -> (status: int, message: string) {
	if action != "check" && action != "build" {return 2, "expected check or build"}
	if !valid_workspace(path) {return 2, "expected a directory containing .hemtt/project.toml"}
	if tool == "" {return 127, "install HEMTT beside a3wb or on PATH"}
	if !os.is_absolute_path(tool) || strings.contains(tool, "\x00") || !os.is_file(tool) {
		return 126, "invalid HEMTT executable"
	}
	child, err := os.process_start(
		{
			command = {tool, action},
			working_dir = path,
			stdin = os.stdin,
			stdout = os.stdout,
			stderr = os.stderr,
		},
	)
	if err != nil {return 126, "could not start HEMTT"}
	state, wait_err := os.process_wait(child)
	if wait_err != nil ||
	   !state.exited ||
	   state.signal != 0 {return 126, "HEMTT terminated unexpectedly"}
	return state.exit_code, ""
}
