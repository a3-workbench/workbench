// SPDX-License-Identifier: MPL-2.0
package toolchain

import "core:fmt"
import "core:os"
import "core:strings"

// Only consider explicit absolute directories. A bare executable name could
// resolve to a file in the caller's current directory on some platforms.
candidate :: proc(directory: string, name := HEMTT) -> string {
	if name != HEMTT && name != WIKI {return ""}
	if !os.is_absolute_path(directory) || strings.contains(directory, "\x00") {return ""}
	path, err := os.join_path({directory, name}, context.temp_allocator)
	if err != nil || !os.is_file(path) {return ""}
	return path
}

find_tool :: proc(name: string) -> string {
	app, err := os.get_executable_directory(context.temp_allocator)
	if err == nil {
		if path := candidate(app, name); path != "" {return path}
	}
	env := os.get_env("PATH", context.temp_allocator)
	dirs, split_err := os.split_path_list(env, context.temp_allocator)
	if split_err != nil {return ""}
	for dir in dirs {
		if path := candidate(dir, name); path != "" {return path}
	}
	return ""
}

run_child :: proc(command: []string, path, label: string) -> (status: int, message: string) {
	child, err := os.process_start(
		{
			command = command,
			working_dir = path,
			stdin = os.stdin,
			stdout = os.stdout,
			stderr = os.stderr,
		},
	)
	if err != nil {return 126, fmt.tprintf("could not start %s", label)}
	state, wait_err := os.process_wait(child)
	if wait_err != nil ||
	   !state.exited ||
	   state.signal != 0 {return 126, fmt.tprintf("%s terminated unexpectedly", label)}
	return state.exit_code, ""
}
