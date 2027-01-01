// SPDX-License-Identifier: MPL-2.0
package toolchain

import "core:os"

LOG_LIMIT :: 128 << 10

Job :: struct {
	running:   bool,
	process:   os.Process,
	pipe:      ^os.File,
	log:       [dynamic]u8,
	status:    int,
	message:   string,
	escape:    int,
	truncated: bool,
}

// Retain only the newest output. Strip ANSI formatting even across reads.
@(private)
collect :: proc(j: ^Job, chunk: []u8) {
	if len(j.log) + len(chunk) > LOG_LIMIT {
		keep := min(len(j.log), LOG_LIMIT / 2)
		copy(j.log[:keep], j.log[len(j.log) - keep:])
		resize(&j.log, keep)
		j.truncated = true
	}
	for c in chunk {
		if j.escape == 1 {j.escape = 2 if c == '[' else 0; continue}
		if j.escape == 2 {
			if c >= 64 && c <= 126 {j.escape = 0}
			continue
		}
		switch c {
		case 27:
			j.escape = 1
		case '\n':
			append(&j.log, c)
		case '\t':
			append(&j.log, ' ')
		case:
			if c >= 32 {append(&j.log, c)}
		}
	}
}

@(private)
drain :: proc(j: ^Job) {
	buf: [8192]u8
	for _ in 0 ..< 32 {
		ready, err := os.pipe_has_data(j.pipe)
		if !ready || err != nil {return}
		n, problem := os.read(j.pipe, buf[:])
		if n > 0 {collect(j, buf[:n])}
		if n == 0 || problem != nil {return}
	}
}

// Nonblocking polling keeps output visible and avoids stalling the UI on
// large builds. Never forward the desktop's terminal input to the child.
poll :: proc(j: ^Job) {
	if !j.running {return}
	drain(j)
	state, err := os.process_wait(j.process, timeout = 0)
	if err == .Timeout {return}
	drain(j)
	os.close(j.pipe)
	j.pipe = nil
	j.running = false
	j.status = state.exit_code
	if err != nil || !state.exited || state.signal != 0 {
		j.status = 126
		j.message = "HEMTT terminated unexpectedly."
	}
}

cancel :: proc(j: ^Job) {
	poll(j)
	if !j.running {return}
	if os.process_kill(j.process) != nil {j.message = "Cannot stop the process."; return}
	_, _ = os.process_wait(j.process)
	drain(j)
	os.close(j.pipe)
	j.pipe = nil
	j.running = false
	j.status = 130
	j.message = "Stopped."
}

destroy_job :: proc(j: ^Job) {
	cancel(j)
	if j.pipe != nil {os.close(j.pipe)}
	delete(j.log)
	j^ = {}
}

// Call only for an explicit user action. HEMTT projects can define hooks.
start :: proc(j: ^Job, tool, action, root: string) -> bool {
	if j.running {return false}
	destroy_job(j)
	j.status = 126
	if action != "format" && action != "check" && action != "build" && action != "release" {
		j.message = "Unknown HEMTT action."
		return false
	}
	if !valid_workspace(root) {j.message = "Missing .hemtt/project.toml."; return false}
	if tool == "" || !os.is_absolute_path(tool) || !os.is_file(tool) {
		j.message = "Install HEMTT beside Workbench or on PATH."
		return false
	}
	reader, writer, err := os.pipe()
	if err != nil {j.message = "Cannot open the output stream."; return false}
	defer os.close(writer)
	child, problem := os.process_start(
		{command = {tool, action}, working_dir = root, stdout = writer, stderr = writer},
	)
	if problem != nil {
		os.close(reader)
		j.message = "Cannot start HEMTT."
		return false
	}
	j.process = child
	j.pipe = reader
	j.running = true
	return true
}
