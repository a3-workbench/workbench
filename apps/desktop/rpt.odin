// SPDX-License-Identifier: MPL-2.0
package main

import "core:fmt"
import "core:os"
import "core:strings"
import sdl "vendor:sdl3"

RPT_Chunk :: 64 << 10
RPT_Backlog :: 8 * RPT_Chunk

RPT_Tail :: struct {
	path:                 string,
	offset:               i64,
	last_poll:            u64,
	anchor:               [64]u8,
	pending:              [2048]u8,
	length, context_left: int,
	skip, clipped:        bool,
	errors, warnings:     int,
}

rpt: RPT_Tail

rpt_active :: proc() -> bool {return rpt.path != ""}

rpt_path :: proc(path: string) -> bool {
	return strings.equal_fold(os.ext(path), ".rpt")
}

choose_rpt :: proc() {
	choose_file(desk.window, report = true)
}

open_rpt :: proc(path: string) -> bool {
	console.visible = true
	if !rpt_path(path) ||
	   !os.is_file(path) {notify(.Error, "Choose a readable .rpt file."); return false}
	next := RPT_Tail {
		path      = strings.clone(path),
		last_poll = sdl.GetTicks(),
	}
	file, err := os.open(path)
	if err != nil {
		delete(next.path)
		notify(.Error, "Could not open report for reading.")
		return false
	}
	defer os.close(file)
	size, problem := os.file_size(file)
	if problem != nil || size < 0 {
		delete(next.path)
		notify(.Error, "Cannot determine report size.")
		return false
	}
	stop_rpt()
	rpt = next
	console.filter = 0
	console.scroll = 0
	console.focus = 0
	notify(.Info, fmt.tprintf("Following %s", os.base(rpt.path)))
	if !read_rpt(file, size, true) {rpt_failure(); return false}
	return true
}

stop_rpt :: proc() {
	if rpt.length > 0 {flush_rpt()}
	delete(rpt.path)
	rpt = {}
}

rpt_failure :: proc() {
	stop_rpt()
	notify(.Warning, "Report unavailable. Reopen the file to resume.")
}

// Reopen briefly with read access. Do not pin the report against rotation
// or perform directory scans. Compare a small boundary sample on each poll.
poll_rpt :: proc() {
	if !rpt_active() {return}
	now := sdl.GetTicks()
	if now - rpt.last_poll < 250 {return}
	rpt.last_poll = now
	if !os.is_file(rpt.path) {rpt_failure(); return}
	file, err := os.open(rpt.path)
	if err != nil {rpt_failure(); return}
	defer os.close(file)
	size, problem := os.file_size(file)
	if problem != nil || size < 0 || !read_rpt(file, size, false) {rpt_failure()}
}

read_rpt :: proc(file: ^os.File, size: i64, initial: bool) -> bool {
	reset := size < rpt.offset
	if !reset && rpt.offset > 0 {
		sample: [64]u8
		n := int(min(rpt.offset, len(sample)))
		count, err := os.read_full_at(file, sample[:n], rpt.offset - i64(n))
		if err != nil || count != n {return false}
		reset = string(sample[:n]) != string(rpt.anchor[:n])
	}
	if reset || initial || size - rpt.offset > RPT_Backlog {
		if reset {notify(.Info, "Report replaced or truncated.")} else if !initial {
			notify(.Warning, "Report backlog exceeded 512 KiB. Jumped to the latest 64 KiB.")
		}
		rpt.context_left = 0
		rpt.length = 0
		rpt.clipped = false
		rpt.offset = max(0, size - RPT_Chunk)
		rpt.skip = rpt.offset > 0
		if rpt.skip {
			prior: [1]u8
			_, err := os.read_full_at(file, prior[:], rpt.offset - 1)
			if err != nil {return false}
			rpt.skip = prior[0] != '\n'
		}
	}
	if size == rpt.offset {return true}
	buf: [RPT_Chunk]u8
	limit := int(min(size - rpt.offset, RPT_Chunk))
	n, err := os.read_full_at(file, buf[:limit], rpt.offset)
	if err != nil || n != limit {return false}
	consume_rpt(buf[:n])
	// Compute the next boundary from bytes already read, including short appends.
	k := min(n, len(rpt.anchor))
	keep := min(len(rpt.anchor) - k, int(min(rpt.offset, len(rpt.anchor))))
	start := int(min(rpt.offset, len(rpt.anchor))) - keep
	for i in 0 ..< keep {rpt.anchor[i] = rpt.anchor[start + i]}
	copy(rpt.anchor[keep:], buf[n - k:n])
	rpt.offset += i64(n)
	return true
}

consume_rpt :: proc(data: []u8) {
	for b in data {
		if rpt.skip {
			if b == '\n' {rpt.skip = false}
			continue
		}
		if b == '\n' {flush_rpt(); continue}
		if b == '\r' {continue}
		if rpt.length == len(rpt.pending) {rpt.clipped = true; continue}
		rpt.pending[rpt.length] = ' ' if b < 32 else b
		rpt.length += 1
	}
}

flush_rpt :: proc() {
	if rpt.clipped {for i in 1 ..= 3 {rpt.pending[len(rpt.pending) - i] = 46}}
	message := strings.trim_space(string(rpt.pending[:rpt.length]))
	rpt.length = 0
	rpt.clipped = false
	if message == "" {return}
	level := rpt_level(message)
	switch level {
	case .Error:
		rpt.errors += 1
	case .Warning:
		rpt.warnings += 1
	case .Info:
	}
	add_message(level, message, true)
}

// Arma writes SQF traces as several records. Keep the expression, pointer
// and source location together when filtering for errors.
rpt_level :: proc(message: string) -> Level {
	line := strings.to_lower(message, context.temp_allocator)
	if strings.contains(line, "warning") ||
	   strings.contains(line, "cannot load texture") ||
	   strings.contains(line, "cannot open object") ||
	   strings.contains(line, "not found") {
		rpt.context_left = 0
		return .Warning
	}
	for token in ([]string{"error ", "error:", "[error]", "undefined variable", "exception code", "assertion failed", "missing ;", "no entry '", "failed to"}) {
		if strings.contains(line, token) {
			rpt.context_left = 5 if strings.contains(line, "error in expression") else 1
			return .Error
		}
	}
	if rpt.context_left > 0 {
		if strings.contains(line, ", line ") || strings.contains(line, "stack trace") {
			rpt.context_left = 0
			return .Error
		}
		rpt.context_left -= 1
		if rpt.context_left > 0 {return .Error}
	}
	return .Info
}
