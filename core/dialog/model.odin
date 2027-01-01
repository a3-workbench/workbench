// SPDX-License-Identifier: MPL-2.0
package dialog

Width :: 80
Height :: 45
Kind :: enum {
	Label,
	Button,
	Edit,
}
Base := [Kind]string {
	.Label  = "RscText",
	.Button = "RscButton",
	.Edit   = "RscEdit",
}
Widget :: struct {
	kind:           Kind,
	id, x, y, w, h: int,
	caption:        [48]u8,
	length:         int,
}
Layout :: struct {
	name:             [48]u8,
	name_length, idd: int,
	items:            [48]Widget,
	count:            int,
}
History :: struct {
	past, future: [dynamic]Layout,
}

label :: proc(w: ^Widget) -> string {return string(w.caption[:w.length])}

set_label :: proc(w: ^Widget, text: string) -> bool {
	if len(text) > len(w.caption) {return false}
	for i in 0 ..< len(text) {
		if text[i] < 32 || text[i] > 126 || text[i] == '"' || text[i] == '\\' {return false}
	}
	w.caption = {}
	copy(w.caption[:], text)
	w.length = len(text)
	return true
}

add :: proc(doc: ^Layout, kind: Kind) -> int {
	if doc.count >= len(doc.items) {return -1}
	id := 1000
	for i in 0 ..< doc.count {id = max(id, doc.items[i].id + 1)}
	if id > 99999 {
		for candidate in 1000 ..= 1000 + doc.count {
			used := false
			for j in 0 ..< doc.count {if doc.items[j].id == candidate {used = true; break}}
			if !used {id = candidate; break}
		}
	}
	i := doc.count
	w := &doc.items[i]
	w^ = Widget {
		kind = kind,
		id   = id,
		x    = 4 + (i / 8) * 9,
		y    = 3 + (i % 8) * 5,
		w    = 20,
		h    = 4,
	}
	set_label(w, fmt_name(kind))
	doc.count += 1
	return i
}

fmt_name :: proc(kind: Kind) -> string {
	names := [Kind]string {
		.Label  = "Label",
		.Button = "Button",
		.Edit   = "Edit",
	}
	return names[kind]
}

remove :: proc(doc: ^Layout, i: int) {
	if i < 0 || i >= doc.count {return}
	for n := i + 1; n < doc.count; n += 1 {doc.items[n - 1] = doc.items[n]}
	doc.count -= 1
	doc.items[doc.count] = {}
}

move :: proc(w: ^Widget, x, y: int) {
	w.x = clamp(x, 0, Width - w.w)
	w.y = clamp(y, 0, Height - w.h)
}

resize :: proc(w: ^Widget, width, height: int) {
	w.w = clamp(width, 4, Width - w.x)
	w.h = clamp(height, 2, Height - w.y)
}

remember :: proc(h: ^History, before, after: ^Layout) {
	if before^ == after^ {return}
	if len(h.past) == 32 {
		copy(h.past[:], h.past[1:])
		pop(&h.past)
	}
	append(&h.past, before^)
	clear(&h.future)
}

restore :: proc(h: ^History, doc: ^Layout, redo := false) -> bool {
	from, to := &h.past, &h.future
	if redo {from, to = to, from}
	if len(from^) == 0 {return false}
	append(to, doc^)
	doc^ = pop(from)
	return true
}

destroy :: proc(h: ^History) {
	delete(h.past)
	delete(h.future)
	h^ = {}
}
