// SPDX-License-Identifier: MPL-2.0
package input

import "core:os"

// Read a bounded snapshot from one handle. Ignore a concurrently appended tail.
read :: proc(path: string, limit: int) -> ([]u8, bool) {
	if !os.is_file(path) {return nil, false}
	file, err := os.open(path)
	if err != nil {return nil, false}
	defer os.close(file)

	size, stat_err := os.file_size(file)
	if stat_err != nil || size <= 0 || size > i64(limit) {return nil, false}
	data := make([]u8, int(size))
	n, read_err := os.read_full(file, data)
	if read_err != nil || n != len(data) {
		delete(data)
		return nil, false
	}
	return data, true
}
