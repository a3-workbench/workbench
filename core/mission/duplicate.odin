// SPDX-License-Identifier: MPL-2.0
package mission

import "core:fmt"
import "core:strconv"
import "core:strings"

Duplicate_Text :: struct {
	inspect_only:                               bool,
	kind:                                       string,
	target, reserved, depth, start, end, close: int,
	id:                                         Token,
	position:                                   [3]Token,
	header:                                     Entity_Header,
}

can_duplicate :: proc(kind: string) -> bool {
	return kind == "Object" || kind == "Marker" || kind == "Trigger"
}

duplicate_block :: proc(
	p: ^Parser,
	scope: Scope,
	depth, start: int,
	item: Item,
	header: Entity_Header,
) {
	d := p.insertion.duplicate
	if scope == .Item {
		id, ok := decimal(item.id.text)
		if !ok || id == d.reserved {p.err = .Duplicate; return}
		if id != d.target {return}
		kind := item.kind.text
		if item.nested ||
		   len(kind) < 2 ||
		   (!d.inspect_only && !can_duplicate(kind[1:len(kind) - 1])) ||
		   item.position[0].text == "" {p.err = .Unsupported; return}
		d.kind = kind[1:len(kind) - 1]
		d.id, d.position = item.id, item.position
		d.depth, d.start, d.end = depth - 1, start, p.token.start + 1
	}
	if scope == .Entities && d.depth == depth && d.close == 0 {
		d.close = p.token.start
		d.header = header
	}
}

Replacement :: struct {
	token: Token,
	value: string,
}

// Keep the original text, including comments and unknown attributes. All
// replacement spans are parser-owned tokens within this exact source.
replace_tokens :: proc(source: string, start, end: int, changes: []Replacement) -> string {
	for i in 1 ..< len(changes) {
		for j := i; j > 0 && changes[j].token.start < changes[j - 1].token.start; j -= 1 {
			changes[j], changes[j - 1] = changes[j - 1], changes[j]
		}
	}
	builder := strings.builder_make(0, end - start + 128)
	cursor := start
	for change in changes {
		strings.write_string(&builder, source[cursor:change.token.start])
		strings.write_string(&builder, change.value)
		cursor = change.token.start + len(change.token.text)
	}
	strings.write_string(&builder, source[cursor:end])
	return strings.to_string(builder)
}

duplicate :: proc(source: string, source_id, new_id: int, position: [3]f64) -> (string, bool) {
	if source_id < 0 ||
	   new_id < 0 ||
	   new_id >= 0x7fffffff ||
	   len(source) > POSITION_DOCUMENT_LIMIT {return "", false}
	d := Duplicate_Text {
		target   = source_id,
		reserved = new_id,
	}
	info := Insertion {
		duplicate = &d,
	}
	_, err := parse(source, -1, insertion = &info)
	if err != .None ||
	   info.version.text != "54" ||
	   info.provider.text == "" ||
	   d.header.items.text == "" ||
	   d.close == 0 {return "", false}
	if len(source) + d.end - d.start > POSITION_DOCUMENT_LIMIT {return "", false}
	changes: [4]Replacement
	id := fmt.aprintf("%d", new_id)
	defer delete(id)
	changes[0] = {d.id, id}
	buf: [3][64]u8
	for v, i in position {
		text, ok := strconv.write_float(buf[i][:], v, 'g', -1, 64, {})
		x, valid := number(text)
		if !ok || !valid || x != v {return "", false}
		changes[i + 1] = {d.position[i], text}
	}
	body := replace_tokens(source, d.start, d.end, changes[:])
	defer delete(body)
	newline := "\r\n" if strings.contains(source, "\r\n") else "\n"
	record := fmt.aprintf("class Item%d {{%s;%s", d.header.count, body, newline)
	defer delete(record)
	items := fmt.aprintf("%d", d.header.count + 1)
	defer delete(items)
	provider := fmt.aprintf("%d", max(info.next, new_id + 1))
	defer delete(provider)
	fields := [3]Replacement {
		{info.provider, provider},
		{d.header.items, items},
		{Token{start = d.close}, record},
	}
	output := replace_tokens(source, 0, len(source), fields[:])
	_, verified := plan_insert(output)
	if verified != .None {delete(output); return "", false}
	return output, true
}
