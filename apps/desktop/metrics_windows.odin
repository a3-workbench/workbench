// SPDX-License-Identifier: MPL-2.0
package main

import win "core:sys/windows"

// Use Kernel32's native entry point so the packaged app needs no PSAPI import library.
foreign import process_kernel "system:Kernel32.lib"
foreign process_kernel {
	K32GetProcessMemoryInfo :: proc "system" (h: win.HANDLE, info: ^win.PROCESS_MEMORY_COUNTERS, size: win.DWORD) -> win.BOOL ---
}

process_ns :: proc() -> (u64, bool) {
	start, stop, kernel, user: win.FILETIME
	if !win.GetProcessTimes(
		win.GetCurrentProcess(),
		&start,
		&stop,
		&kernel,
		&user,
	) {return 0, false}
	k := u64(kernel.dwHighDateTime) << 32 | u64(kernel.dwLowDateTime)
	u := u64(user.dwHighDateTime) << 32 | u64(user.dwLowDateTime)
	return (k + u) * 100, true
}

resident_bytes :: proc() -> u64 {
	info: win.PROCESS_MEMORY_COUNTERS
	info.cb = size_of(info)
	if !K32GetProcessMemoryInfo(win.GetCurrentProcess(), &info, info.cb) {return 0}
	return u64(info.WorkingSetSize)
}
