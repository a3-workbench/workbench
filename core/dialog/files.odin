// SPDX-License-Identifier: MPL-2.0
package dialog

import "../input"
import "core:fmt"
import "core:os"
import "core:strings"

load :: proc(path: string) -> (Layout, bool) {
	bytes, ok := input.read(path, 8192)
	if !ok {return {}, false}
	defer delete(bytes)
	return decode(string(bytes))
}

write_new :: proc(path, source: string) -> bool {
	f, err := os.open(path, {.Write, .Create, .Excl})
	if err != nil {return false}
	n, write_err := os.write(f, transmute([]u8)source)
	close_err := os.close(f)
	if n != len(source) || write_err != nil || close_err != nil {
		_ = os.remove(path)
		return false
	}
	return true
}

// A new layout is created exclusively. Updates use a sibling temporary file
// and only replace a layout that still matches the last loaded state.
save :: proc(path: string, doc, previous: ^Layout) -> bool {
	if !strings.has_suffix(path, ".a3dialog") {return false}
	source := serialize(doc)
	if source == "" {return false}
	defer delete(source)
	if previous == nil {return write_new(path, source)}
	dir := os.dir(path)
	if dir == "" {dir = "."}
	f, err := os.create_temp_file(dir, ".a3dialog-*.tmp")
	if err != nil {return false}
	tmp := strings.clone(os.name(f))
	defer delete(tmp)
	n, write_err := os.write(f, transmute([]u8)source)
	close_err := os.close(f)
	defer _ = os.remove(tmp)
	if n != len(source) || write_err != nil || close_err != nil {return false}
	current, ok := load(path)
	if !ok || current != previous^ {return false}
	return os.rename(tmp, path) == nil
}

// Only compare valid sibling layouts. IDCs are local to one display.
// The source with the same stem as the generated HPP is the current layout.
sibling_issue :: proc(path: string, doc: ^Layout) -> string {
	dir := os.dir(path)
	if dir == "" {dir = "."}
	files, err := os.read_directory_by_path(dir, 8193, context.allocator)
	defer os.file_info_slice_delete(files, context.allocator)
	if err != nil && err != .EOF {return "Cannot read the dialog folder."}
	if len(files) > 8192 {return "Use a smaller folder for dialog conflict checks."}
	base := os.base(path)
	own := fmt.tprintf("%s.a3dialog", base[:len(base) - 4])
	for entry in files {
		if entry.type != .Regular ||
		   !strings.equal_fold(os.ext(entry.name), ".a3dialog") {continue}
		if own == entry.name ||
		   (ODIN_OS == .Windows && strings.equal_fold(own, entry.name)) {continue}
		filename, problem := os.join_path({dir, entry.name}, context.temp_allocator)
		if problem != nil {continue}
		other, valid := load(filename)
		if !valid {continue}
		if strings.equal_fold(
			display_name(doc),
			display_name(&other),
		) {return "Display class conflicts with another layout in this folder."}
		if display_id(doc) ==
		   display_id(&other) {return "Display ID conflicts with another layout in this folder."}
	}
	return ""
}

export_checked :: proc(path: string, doc: ^Layout) -> string {
	if !strings.has_suffix(path, ".hpp") ||
	   doc.count == 0 {return "Export requires controls and an .hpp filename."}
	if msg := validation_error(doc); msg != "" {return msg}
	if msg := sibling_issue(path, doc); msg != "" {return msg}
	source := export_hpp(doc)
	defer delete(source)
	if !write_new(path, source) {return "Export needs a writable folder and unused .hpp filename."}
	return ""
}

export_file :: proc(path: string, doc: ^Layout) -> bool {
	return export_checked(path, doc) == ""
}
