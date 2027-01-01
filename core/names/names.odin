// SPDX-License-Identifier: MPL-2.0
package names

import "../pbo"
import "core:fmt"
import "core:os"
import "core:strings"

Table :: map[string]string
Max_Entries :: 32768
Max_XML :: 8 << 20

destroy :: proc(table: ^Table) {
	for key, title in table^ {
		delete(key)
		delete(title)
	}
	delete(table^)
	table^ = nil
}

// The installed language archives conventionally name CfgVehicles strings
// after their classes. These labels are display hints only, never identifiers.
class_key :: proc(id: string) -> string {
	if len(id) < 9 || len(id) > 160 || !strings.has_suffix(id, "0") {return ""}
	for ch in id {
		if !('a' <= ch && ch <= 'z' ||
			   'A' <= ch && ch <= 'Z' ||
			   '0' <= ch && ch <= '9' ||
			   ch == '_') {return ""}
	}
	for prefix in ([]string{"str_a3_c_cfgvehicles_", "str_a3_cfgvehicles_", "str_a3_"}) {
		if len(id) <= len(prefix) + 1 || !strings.equal_fold(id[:len(prefix)], prefix) {continue}
		key := id[len(prefix):len(id) - 1]
		if len(prefix) == 7 &&
		   (len(key) < 2 || !strings.equal_fold(key[len(key) - 2:], "_f")) {return ""}
		return strings.to_lower(key)
	}
	return ""
}

title_of :: proc(block, start, finish: string) -> string {
	i := strings.index(block, start)
	if i < 0 {return ""}
	body := block[i + len(start):]
	j := strings.index(body, finish)
	if j <= 0 || j > 128 {return ""}
	for ch in body[:j] {
		if ch < 32 || ch == 127 || ch == '<' || ch == '&' || ch == 0xfffd {return ""}
	}
	return strings.trim_space(body[:j])
}

// Only read flat Key elements. No XML expansion, nested markup, or external
// resources. Consume each block once and bound even malformed records.
parse :: proc(table: ^Table, xml: string) {
	if len(xml) > Max_XML {return}
	rest := xml
	prefix :: "<Key ID=\""
	for len(table^) < Max_Entries {
		i := strings.index(rest, prefix)
		if i < 0 {return}
		rest = rest[i + len(prefix):]
		end := strings.index(rest, "</Key>")
		if end < 0 {return}
		block := rest[:end]
		rest = rest[end + 6:]
		if len(block) > 8192 {continue}
		j := strings.index(block, "\">")
		if j < 0 {continue}
		key := class_key(block[:j])
		if key == "" {continue}
		title := title_of(block[j + 2:], "<English>", "</English>")
		if title == "" {title = title_of(block[j + 2:], "<Original>", "</Original>")}
		if title == "" || key in table^ {delete(key); continue}
		table^[key] = strings.clone(title)
	}
}

archive :: proc(table: ^Table, path: string) {
	index, err := pbo.open(path)
	if err != "" {return}
	defer pbo.destroy(&index)
	for entry in index.entries {
		if !strings.equal_fold(entry.name, "stringtable.xml") {continue}
		if entry.compressed || entry.stored_size == 0 || entry.stored_size > Max_XML {return}
		file, open_err := os.open(path)
		if open_err != nil {return}
		defer os.close(file)
		bytes := make([]u8, int(entry.stored_size))
		defer delete(bytes)
		n, read_err := os.read_full_at(file, bytes, entry.offset)
		if read_err == nil && n == len(bytes) {parse(table, string(bytes))}
		return
	}
}

load :: proc(addons: string) -> Table {
	table: Table
	if addons == "" || !os.is_dir(addons) {return nil}
	for rel in ([]string{"language_f.pbo", "../Expansion/Addons/language_f_exp.pbo", "../AoW/Addons/language_f_aow.pbo", "../Enoch/Addons/language_f_enoch.pbo", "language_f_beta.pbo", "language_f_gamma.pbo", "../Argo/Addons/language_f_argo.pbo", "../Orange/Addons/language_f_orange.pbo", "../Tank/Addons/language_f_tank.pbo", "../Jets/Addons/language_f_jets.pbo"}) {
		if len(table) >= Max_Entries {break}
		path := fmt.aprintf("%s/%s", addons, rel)
		defer delete(path)
		archive(&table, path)
	}
	return table
}
