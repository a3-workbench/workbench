// SPDX-License-Identifier: MPL-2.0
package mission

import "core:strconv"


// Track only the root entity array and the editor's item allocator. Other
// scopes (e.g. links, addon metadata and markers) have separate counters.
Insertion :: struct {
	duplicate:                                 ^Duplicate_Text,
	version, provider, items:                  Token,
	editor_seen, provider_seen, entities_seen: bool,
	count, close, next:                        int,
}

Entity_Header :: struct {
	items: Token,
	count: int,
}

@(private)
decimal :: proc(s: string) -> (int, bool) {
	if len(s) == 0 || len(s) > 10 {return 0, false}
	for i in 0 ..< len(s) {if !digit(s[i]) {return 0, false}}
	n, ok := strconv.parse_int(s, 10)
	return n, ok && n <= 0x7fffffff
}

sequential_item :: proc(name: string, expected: int) -> bool {
	digits := name[len("Item"):]
	n, ok := decimal(digits)
	return ok && n == expected && (len(digits) == 1 || digits[0] != '0')
}

begin_insert_block :: proc(p: ^Parser, scope: Scope, depth: int) {
	seen: ^bool
	#partial switch scope {
	case .Editor_Data:
		seen = &p.insertion.editor_seen
	case .Item_Provider:
		seen = &p.insertion.provider_seen
	case .Entities:
		if depth != 2 {return}
		seen = &p.insertion.entities_seen
	case:
		return
	}
	if seen^ {p.err = .Duplicate}
	seen^ = true
}

// Take over parsing only the scalar metadata fields used by the writer.
insert_field :: proc(p: ^Parser, scope: Scope, key: string, header: ^Entity_Header) -> bool {
	token: ^Token
	if scope == .Root && key == "version" {token = &p.insertion.version}
	if scope == .Item_Provider && key == "nextID" {token = &p.insertion.provider}
	if scope == .Entities && key == "items" {token = &header.items}
	if token == nil {return false}
	if token.text != "" {p.err = .Duplicate; return true}
	expect(p, "=")
	if p.err != .None {return true}
	n, ok := decimal(p.token.text)
	if !ok {p.err = .Syntax; return true}
	token^ = p.token
	if scope == .Item_Provider {p.insertion.next = max(p.insertion.next, n)}
	advance(p)
	expect(p, ";")
	return true
}

end_insert_block :: proc(p: ^Parser, scope: Scope, depth: int, header: Entity_Header) {
	if scope != .Entities {return}
	if header.items.text != "" {
		n, _ := decimal(header.items.text)
		if n != header.count {p.err = .Syntax; return}
	}
	if depth == 2 {
		p.insertion.items = header.items
		p.insertion.count = header.count
		p.insertion.close = p.token.start
	}
}

@(private)
plan_insert :: proc(source: string) -> (Insertion, Error) {
	if len(source) > POSITION_DOCUMENT_LIMIT {return {}, .Unsupported}
	info: Insertion
	_, err := parse(source, -1, insertion = &info)
	if err != .None {return {}, err}
	if info.version.text != "54" ||
	   info.provider.text == "" ||
	   info.items.text == "" ||
	   info.next >= 0x7fffffff {
		return {}, .Unsupported
	}
	return info, .None
}

// Use the provider as a lower bound, including IDs reserved by removed items.
next_id :: proc(source: string) -> (int, Error) {
	info, err := plan_insert(source)
	return info.next, err
}

// An unowned text template. Do not delete the returned string.
new_document :: proc() -> string {
	return(
		`version=54;
class EditorData
{
    moveGridStep=1;
    angleGridStep=0.2617994;
    scaleGridStep=1;
    class ItemIDProvider
    {
        nextID=0;
    };
};
binarizationWanted=0;
addons[]={};
class Mission
{
    class Intel
    {
        year=2035;
        month=7;
        day=6;
        hour=12;
        minute=0;
    };
    class Entities
    {
        items=0;
    };
};
` \
	)
}
