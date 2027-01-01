// SPDX-License-Identifier: MPL-2.0
package publish

import "../input"
import "core:fmt"
import "core:os"
import "core:strings"

safe_value :: proc(value: string) -> bool {
	if strings.trim_space(value) == "" {return false}
	for ch in value {
		if ch < 32 || ch == 127 || ch == '"' || ch == '\\' || ch == 0xfffd {return false}
	}
	return true
}

valid_id :: proc(id: string) -> bool {
	if id == "" {return true}
	if id[0] == '0' || len(id) > 20 {return false}
	for ch in id {if ch < '0' || ch > '9' {return false}}
	return len(id) < 20 || id < "18446744073709551615"
}

preview_ok :: proc(path: string) -> bool {
	data, ok := input.read(path, (1 << 20) - 1)
	if !ok {return false}
	defer delete(data)
	ext := os.ext(path)
	if strings.equal_fold(
		ext,
		".png",
	) {return strings.has_prefix(string(data), "\x89PNG\r\n\x1a\n")}
	if strings.equal_fold(ext, ".jpg") || strings.equal_fold(ext, ".jpeg") {
		return strings.has_prefix(string(data), "\xff\xd8\xff")
	}
	return false
}

// SteamCMD reads local absolute paths. Use forward slashes on Windows to
// avoid KeyValues escape sequences. Refuse literal backslashes on Unix.
absolute :: proc(path: string) -> string {
	result, err := os.get_absolute_path(path, context.allocator)
	if err != nil {return ""}
	when ODIN_OS == .Windows {
		for &ch in transmute([]u8)result {if ch == '\\' {ch = '/'}}
	}
	return result
}

has_content :: proc(directory: string) -> bool {
	if !os.is_dir(directory) {return false}
	f, err := os.open(directory)
	if err != nil {return false}
	defer os.close(f)
	it := os.read_directory_iterator_create(f)
	defer os.read_directory_iterator_destroy(&it)
	_, _, found := os.read_directory_iterator(&it)
	return found
}

prepare :: proc(directory, destination, title, preview, id: string) -> string {
	if !valid_id(id) {return "Expected a positive Workshop ID or omit --id."}
	if !safe_value(title) ||
	   len(title) >
		   128 {return "Use a title of 1 to 128 bytes without quotes, backslashes or control characters."}
	if !strings.equal_fold(os.ext(destination), ".vdf") {return "Expected a new .vdf file."}
	if !has_content(directory) {return "Select a nonempty staged content directory."}
	if !preview_ok(preview) {return "Expected a PNG or JPEG preview under 1 MiB."}
	content := absolute(directory)
	defer delete(content)
	image := absolute(preview)
	defer delete(image)
	parent := os.dir(destination)
	folder := absolute(parent == "" ? "." : parent)
	defer delete(folder)
	if !safe_value(content) ||
	   !safe_value(image) ||
	   folder == "" {return "Invalid path for Workshop manifest."}
	root := strings.trim_suffix(content, "/")
	if root == "" ||
	   strings.equal_fold(root, folder) ||
	   (len(folder) > len(root) &&
			   folder[len(root)] == '/' &&
			   strings.equal_fold(folder[:len(root)], root)) {
		return "Save the manifest outside the staged content directory."
	}
	doc := fmt.aprintf(
		`"workshopitem"
%s
	"appid" "107410"
	"publishedfileid" "%s"
	"contentfolder" "%s"
	"previewfile" "%s"
	"visibility" "2"
	"title" "%s"
}
`,
		"{",
		id == "" ? "0" : id,
		content,
		image,
		title,
	)
	defer delete(doc)
	file, err := os.open(destination, {.Write, .Create, .Excl})
	if err != nil {return "Cannot create manifest. Choose a new file."}
	n, write_err := os.write_string(file, doc)
	close_err := os.close(file)
	if write_err != nil || n != len(doc) || close_err != nil {
		_ = os.remove(destination)
		return "Cannot write manifest."
	}
	return ""
}
