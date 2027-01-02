// SPDX-License-Identifier: MPL-2.0
package main

import "core:fmt"
import sdl "vendor:sdl3"

// The editor sleeps between events. Sample only successful presentations
// and discard idle gaps instead of scheduling extra frames to update the bar.
Frame_Meter :: struct {
	first, last, intervals: u64,
	fps:                    f64,
	started:                bool,
}

@(private = "file")
frames: Frame_Meter

frame_idle :: proc(m: ^Frame_Meter, now: u64) -> bool {
	return !m.started || now < m.last || now - m.last >= 500_000_000
}

record_frame :: proc(m: ^Frame_Meter, now: u64) {
	if frame_idle(m, now) {
		m^ = {
			first   = now,
			last    = now,
			started = true,
		}
		return
	}
	m.last = now
	m.intervals += 1
	elapsed := now - m.first
	if elapsed < 500_000_000 {return}
	m.fps = f64(m.intervals) * 1e9 / f64(elapsed)
	m.first, m.intervals = now, 0
}

present_frame :: proc(r: ^sdl.Renderer) -> bool {
	if !sdl.RenderPresent(r) {return false}
	record_frame(&frames, sdl.GetTicksNS())
	return true
}

Process_Meter :: struct {
	stamp, total, memory:     u64,
	cpu:                      f64,
	started, valid, measured: bool,
}
@(private = "file")
meter: Process_Meter

// CPU is this process's share of total logical CPU time over the last sample.
sample_meter :: proc(m: ^Process_Meter) {
	now := sdl.GetTicksNS()
	if m.started && now - m.stamp < 1_000_000_000 {return}
	total, ok := process_ns()
	m.measured = ok && m.valid && total >= m.total && now > m.stamp
	if m.measured {
		cores := max(1, sdl.GetNumLogicalCPUCores())
		m.cpu = min(100, 100 * f64(total - m.total) / f64(now - m.stamp) / f64(cores))
	}
	m.stamp, m.total, m.memory = now, total, resident_bytes()
	m.valid, m.started = ok, true
}

Grip :: struct {
	window:                   ^sdl.Window,
	installed:                bool,
	left, top, right, bottom: i32,
}
@(private = "file")
grip: Grip

grip_hit :: proc "c" (window: ^sdl.Window, point: ^sdl.Point, data: rawptr) -> sdl.HitTestResult {
	g := cast(^Grip)data
	if point.x >= g.left &&
	   point.y >= g.top &&
	   point.x < g.right &&
	   point.y < g.bottom {return .RESIZE_BOTTOMRIGHT}
	return .NORMAL
}

draw_grip :: proc(r: ^sdl.Renderer) {
	win := desk.window
	if win == nil {return}
	if grip.window != win {
		grip = Grip {
			window = win,
		}
		grip.installed = sdl.SetWindowHitTest(win, grip_hit, &grip)
	}
	// Draw the grip even when the compositor owns native resizing.
	grip.right, grip.bottom = 0, 0
	flags := sdl.GetWindowFlags(win)
	if .FULLSCREEN in flags || .MAXIMIZED in flags || .RESIZABLE not_in flags {return}
	w, h: i32
	if !sdl.GetWindowSize(win, &w, &h) || desk.w <= 0 || desk.h <= 0 {return}
	grip.right, grip.bottom = w, h
	grip.left = w - max(1, 22 * w / i32(desk.w))
	grip.top = h - max(1, 22 * h / i32(desk.h))
	for i in 0 ..< 3 {
		for j in 0 ..< 3 - i {dialog_rect(r, desk.w - 7 - i * 5, desk.h - 7 - j * 5, 2, 2, Soft)}
	}
}

draw_metrics :: proc(r: ^sdl.Renderer, y: int) -> int {
	draw_grip(r)
	sample_meter(&meter)
	fps := "FPS  —"
	if !frame_idle(&frames, sdl.GetTicksNS()) &&
	   frames.fps > 0 {fps = fmt.tprintf("FPS  %.0f", frames.fps)}
	cpu := "CPU  —"
	if meter.measured {cpu = fmt.tprintf("CPU  %.1f%%", meter.cpu)}
	ram := "RAM  —"
	if meter.memory > 0 {ram = fmt.tprintf("RAM  %d MiB", (meter.memory + 524288) >> 20)}
	x := desk.w - 28
	for label in ([3]string{ram, cpu, fps}) {
		width := ui_width(label)
		x -= width
		ui_text(r, x, y + 5, label, Soft)
		x -= 13
		dialog_rect(r, x, y + 7, 1, 14, Border)
		x -= 12
	}
	return x
}
