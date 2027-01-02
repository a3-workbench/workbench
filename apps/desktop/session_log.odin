// SPDX-License-Identifier: MPL-2.0
package main

import "core:fmt"
import "core:os"
import sdl "vendor:sdl3"

Session_Log :: struct {
	file:    ^os.File,
	bytes:   [dynamic]u8,
	last:    u64,
	written: int,
}
session_log: Session_Log

start_log :: proc(root: string) -> string {
	if root == "" || session_log.file != nil {return ""}
	if !os.is_dir(root) && os.make_directory_all(root) != nil {return ""}
	for i in 1 ..= 9999 {
		path := fmt.tprintf("%s/workbench-%04d.log", root, i)
		file, err := os.open(path, {.Write, .Create, .Excl})
		if err == .Exist {continue}
		if err != nil {return ""}
		session_log.file = file
		return path
	}
	return ""
}

flush_log :: proc() -> bool {
	l := &session_log
	if l.file == nil || len(l.bytes) == 0 {return true}
	ok := l.written + len(l.bytes) <= 16 << 20
	if ok {
		n, err := os.write(l.file, l.bytes[:])
		ok = err == nil && n == len(l.bytes)
		l.written += n
	}
	clear(&l.bytes)
	l.last = sdl.GetTicks()
	return ok
}

finish_log :: proc() -> bool {
	l := &session_log
	if l.file == nil {return true}
	ok := flush_log()
	err := os.close(l.file)
	delete(l.bytes)
	session_log = {}
	return ok && err == nil
}

close_log :: proc() {
	if !finish_log() {fmt.eprintln("Failed to finish the editor log.")}
}

record_log :: proc(line: Log_Line) {
	l := &session_log
	if l.file == nil || line.report {return}
	prefix := fmt.tprintf("%d ms [%s] ", line.stamp, levels[line.level])
	append(&l.bytes, ..transmute([]u8)prefix)
	for c in transmute([]u8)line.message {append(&l.bytes, c if c >= 32 else u8(32))}
	append(&l.bytes, 10)
	if line.level == .Error || len(l.bytes) >= 16384 || line.stamp - l.last >= 5000 {
		if !flush_log() {
			close_log()
			notify(.Error, "Logging stopped. Check free space and the 16 MiB limit.")
		}

	}
}

toggle_log :: proc() {
	if session_log.file != nil {
		ok := finish_log()
		if ok {notify(.Info, "Log saved.")} else {notify(.Error, "Could not finish writing the log.")}
		return
	}
	base := pref_file()
	if base == "" {notify(.Error, "Cannot locate the preferences folder."); return}
	path := start_log(fmt.tprintf("%s/logs", os.dir(base)))
	if path == "" {notify(.Error, "Could not create a log in the preferences folder."); return}
	for i in max(0, console.total - len(console.lines)) ..< console.total {
		record_log(console.lines[i % len(console.lines)])
	}
	if session_log.file != nil {notify(.Info, fmt.tprintf("Logging to %s", path))}
}
