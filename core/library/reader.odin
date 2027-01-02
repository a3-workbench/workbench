// SPDX-License-Identifier: MPL-2.0
package library

// A worker only borrows immutable mount names and paths. Each reader owns
// its lazy directory indices and loaded flags. Join before unmounting.
fork_reader :: proc(source: ^Index) -> Index {
	reader := Index {
		prefixes = source.prefixes,
	}
	for &a in source.archives {
		append(&reader.archives, Archive{path = a.path, size = a.size})
	}
	return reader
}

destroy_reader :: proc(reader: ^Index) {
	reader.prefixes = nil
	clear(&reader.archives)
	destroy(reader)
}
