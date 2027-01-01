// SPDX-License-Identifier: MPL-2.0
package dialog

import "../input"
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

export_file :: proc(path: string, doc: ^Layout) -> bool {
	if !strings.has_suffix(path, ".hpp") || doc.count == 0 {return false}
	source := export_hpp(doc)
	defer delete(source)
	return write_new(path, source)
}
