// SPDX-License-Identifier: MPL-2.0
package publish

import "../input"
import "core:fmt"
import "core:os"
import "core:strings"
import "core:testing"

@(test)
manifest_values :: proc(t: ^testing.T) {
	for bad in ([]string{"", " ", "Title\nnext", "a\"b", "a\\b", "a\x00b"}) {
		testing.expect(t, !safe_value(bad))
	}
	for bad in ([]string{"0", "08", "-1", "1e3", "18446744073709551616", "5\n"}) {
		testing.expect(t, !valid_id(bad))
	}
	testing.expect(t, valid_id("12345678901234567890"))
}

@(test)
prepare_private :: proc(t: ^testing.T) {
	dir, err := os.mkdir_temp("", "publisher-*", context.allocator)
	testing.expect(t, err == nil)
	if err != nil {return}
	defer delete(dir)
	defer _ = os.remove_all(dir)
	content := fmt.tprintf("%s/content folder", dir)
	testing.expect(t, os.mkdir(content) == nil)
	image := fmt.tprintf("%s/content folder/thumb.png", dir)
	path := fmt.tprintf("%s/private.vdf", dir)
	testing.expect(t, prepare(content, path, "Test", image, "") != "")
	testing.expect(
		t,
		os.write_entire_file(image, transmute([]u8)string("\x89PNG\r\n\x1a\n")) == nil,
	)
	testing.expect(
		t,
		prepare(content, fmt.tprintf("%s/bad.vdf", content), "Test", image, "") != "",
	)
	testing.expect_value(t, prepare(content, path, "Test 42", image, ""), "")
	testing.expect(t, prepare(content, path, "Changed", image, "555") != "")
	data, ok := input.read(path, 4096)
	testing.expect(t, ok)
	defer delete(data)
	testing.expect(t, strings.has_prefix(string(data), "\"workshopitem\"\n{\n"))
	for field in ([]string{`"appid" "107410"`, `"publishedfileid" "0"`, `"visibility" "2"`, `"title" "Test 42"`, content, image}) {
		testing.expect(t, strings.contains(string(data), field))
	}
}
