// SPDX-License-Identifier: MPL-2.0
package scene

import "../mission"
import "core:fmt"
import "core:strings"

// Eden's failure outro really is spelled OutroLoose.
// https://community.bistudio.com/wiki/Mission.sqm
Section_Names :: [4]string{"Mission", "Intro", "OutroWin", "OutroLoose"}

@(private)
Section_Root :: struct {
	offsets:                           [4]int,
	count_at, count_end, entries, end: int,
}

@(private)
record_section :: proc(root: ^Section_Root, name: string, offset: int) -> bool {
	for key, i in Section_Names {
		if !strings.equal_fold(name, key) {continue}
		if key != name || root.offsets[i] != 0 {return false}
		root.offsets[i] = offset
	}
	return true
}

@(private)
section_text :: proc(source: string, root: ^Section_Root) -> bool {
	p := mission.Parser {
		source = source,
	}
	if strings.has_prefix(source, "\xEF\xBB\xBF") {p.at = 3}
	mission.advance(&p)
	depth := 0
	for p.err == .None && p.token.text != "" {
		switch p.token.text {
		case "class":
			if depth == 0 {
				mission.advance(&p)
				if !record_section(root, p.token.text, p.token.start) {return false}
			}
		case "{":
			depth += 1
		case "}":
			depth -= 1
		}
		mission.advance(&p)
	}
	return p.err == .None && depth == 0
}

@(private)
section_layout :: proc(source: string) -> (Section_Root, bool) {
	if len(source) > 32 << 20 {return {}, false}
	root: Section_Root
	valid: bool
	if is_binary(source) {
		valid = section_binary(source, &root)
	} else {
		valid = section_text(source, &root)
	}
	return root, valid && root.offsets[0] != 0
}

// Swap only class identifiers. The combined header length stays unchanged,
// so existing raP pointers and all unrelated content stay byte-identical.
@(private)
exchange :: proc(source: string, root: Section_Root, index: int) -> (string, bool) {
	keys := Section_Names
	a, b := root.offsets[0], root.offsets[index]
	left, right := keys[0], keys[index]
	if a == 0 || b == 0 {return "", false}
	if a > b {a, b = b, a; left, right = right, left}
	out := make([]u8, len(source))
	at := copy(out, source[:a])
	at += copy(out[at:], right)
	at += copy(out[at:], source[a + len(left):b])
	at += copy(out[at:], left)
	copy(out[at:], source[b + len(right):])
	points, err := read(string(out))
	delete(points)
	if err != .None {delete(out); return "", false}
	return string(out), true
}

// Apply exactly once to an encoded editing buffer before publishing a copy.
// On success the caller owns the result, including for the main mission.
restore_section :: proc(source: string, index: int) -> (string, bool) {
	if index < 0 || index >= len(Section_Names) || len(source) > 32 << 20 {return "", false}
	if index == 0 {return strings.clone(source), true}
	root, ok := section_layout(source)
	if !ok {return "", false}
	return exchange(source, root, index)
}

// Input must be in the original class order, never another active view.
// The returned copy exposes the chosen class to the existing Mission parser.
activate_section :: proc(source: string, index: int) -> (string, bool, bool) {
	if index < 0 || index >= len(Section_Names) {return "", false, false}
	root, valid := section_layout(source)
	if !valid {return "", false, false}
	points, err := read(source)
	delete(points)
	if err != .None {return "", false, false}
	if index == 0 {return strings.clone(source), false, true}
	if root.offsets[index] != 0 {
		out, ok := exchange(source, root, index)
		return out, false, ok
	}
	keys := Section_Names
	expanded: string
	if is_binary(source) {
		expanded = add_binary_section(source, root, keys[index])
	} else {
		fresh := mission.new_document()
		start := strings.index(fresh, "class Mission")
		if start < 0 {return "", false, false}
		expanded = fmt.aprintf(
			"%s\nclass %s%s",
			source,
			keys[index],
			fresh[start + len("class Mission"):],
		)
	}
	if expanded == "" {return "", false, false}
	defer delete(expanded)
	out, ok := restore_section(expanded, index)
	return out, ok, ok
}
