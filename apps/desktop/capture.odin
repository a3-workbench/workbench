// SPDX-License-Identifier: MPL-2.0
package main

import "core:fmt"
import "core:os"
import "core:strings"
import sdl "vendor:sdl3"

capture_pending: bool
capture_folder :: proc() -> string {
	path := pref_file()
	if path == "" {return ""}
	return fmt.tprintf("%s/screenshots", os.dir(path))
}

capture_frame :: proc(r: ^sdl.Renderer, root: string) -> string {
	if root == "" || (!os.is_dir(root) && os.make_directory(root) != nil) {return ""}
	surface := sdl.RenderReadPixels(r, nil)
	if surface == nil {return ""}
	defer sdl.DestroySurface(surface)
	io := sdl.IOFromDynamicMem()
	if io == nil {return ""}
	defer sdl.CloseIO(io)
	if !sdl.SavePNG_IO(surface, io, false) {return ""}
	n := sdl.GetIOSize(io)
	if n <= 0 || n > 256 << 20 {return ""}
	mem := sdl.GetPointerProperty(
		sdl.GetIOProperties(io),
		sdl.PROP_IOSTREAM_DYNAMIC_MEMORY_POINTER,
		nil,
	)
	if mem == nil {return ""}
	bytes := (cast([^]u8)mem)[:int(n)]
	for i in 1 ..= 9999 {
		name := fmt.tprintf("%s/workbench-%04d.png", root, i)
		file, err := os.open(name, {.Write, .Create, .Excl})
		if err == .Exist {continue}
		if err != nil {return ""}
		written, problem := os.write(file, bytes)
		closed := os.close(file)
		if written != len(bytes) ||
		   problem != nil ||
		   closed != nil {_ = os.remove(name); return ""}
		return name
	}
	return ""
}

show_captures :: proc() {
	dir := capture_folder()
	if dir == "" ||
	   (!os.is_dir(dir) &&
			   os.make_directory(dir) !=
				   nil) {notify(.Error, "Cannot open screenshots folder."); return}
	path, _ := strings.replace_all(dir, "\\", "/", context.temp_allocator)
	if ODIN_OS == .Windows {path = fmt.tprintf("/%s", path)}
	if !sdl.OpenURL(fmt.ctprintf("file://%s", path)) {notify(.Error, dir)}
}
