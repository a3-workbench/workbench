// SPDX-License-Identifier: MPL-2.0
package mcp

import "../library"
import "../terrain"
import "core:encoding/json"
import "core:fmt"
import "core:os"
import "core:strings"
import "core:unicode/utf8"

Server :: struct {
	classes:      library.Class_List,
	catalogued:   bool,
	dir:          ^os.File,
	root, addons: string,
	writable:     bool,
	world_id:     string,
	grid:         terrain.Heightmap,
	scenery:      bool,
	world:        terrain.World,
	index:        terrain.Spatial,
}

destroy :: proc(s: ^Server) {
	library.destroy_list(&s.classes)
	clear_world(s)
}

clear_world :: proc(s: ^Server) {
	delete(s.world_id)
	s.world_id = ""
	delete(s.grid.samples)
	s.grid = {}
	s.scenery = false
	terrain.destroy_world(&s.world)
	terrain.destroy_index(&s.index)
}

encode :: proc(value: any) -> string {
	data, err := json.marshal(value, {}, context.temp_allocator)
	if err != nil {return "null"}
	return string(data)
}

join :: proc(parts: []string) -> string {
	return strings.concatenate(parts, context.temp_allocator)
}

rpc_error :: proc(id: string, code: int, message: string) -> string {
	return join(
		{
			`{"jsonrpc":"2.0","id":`,
			id,
			`,"error":{"code":`,
			fmt.tprintf("%d", code),
			`,"message":`,
			encode(message),
			"}}",
		},
	)
}

text :: proc(obj: json.Object, key: string) -> string {
	s, _ := obj[key].(string)
	return s
}

handle :: proc(s: ^Server, line: string) -> string {
	if !bounded_depth(line) ||
	   !utf8.valid_string(line) ||
	   strings.index_byte(line, 0) >= 0 {return rpc_error("null", -32700, "Parse error")}
	raw, err := json.parse(line, .JSON, true, context.temp_allocator)
	if err != nil {return rpc_error("null", -32700, "Parse error")}
	req, object := raw.(json.Object)
	method := text(req, "method")
	if !object ||
	   text(req, "jsonrpc") != "2.0" ||
	   method == "" {return rpc_error("null", -32600, "Invalid request")}
	if !("id" in req) {return ""}
	id := "null"
	#partial switch v in req["id"] {
	case string:
		id = encode(v)
	case i64:
		id = encode(v)
	case:
		return rpc_error("null", -32600, "Invalid request id")
	}
	params, _ := req["params"].(json.Object)
	result: string
	switch method {
	case "initialize":
		protocol := text(params, "protocolVersion")
		switch protocol {
		case "2024-11-05", "2025-03-26", "2025-06-18", "2025-11-25":
		case:
			protocol = "2025-06-18"
		}
		result = join(
			{
				`{"protocolVersion":`,
				encode(protocol),
				`,"capabilities":{"tools":{}},"serverInfo":{"name":"a3-workbench","version":"0.1.0"}}`,
			},
		)
	case "ping":
		result = "{}"
	case "tools/list":
		result = tools(s)
	case "tools/call":
		name := text(params, "name")
		args, ok := params["arguments"].(json.Object)
		if !ok && "arguments" in params {return rpc_error(id, -32602, "Invalid arguments")}
		desc, found := lookup(s, name)
		if !found {return rpc_error(id, -32602, "Unknown or disabled tool")}
		content, failed := call(s, desc, args)
		result = join(
			{
				`{"content":[{"type":"text","text":`,
				encode(content),
				`}],"isError":`,
				encode(failed),
				"}",
			},
		)
	case:
		return rpc_error(id, -32601, "Method not found")
	}
	return join({`{"jsonrpc":"2.0","id":`, id, `,"result":`, result, "}"})
}

// A stdio transport has one JSON value per line. Drain oversized messages
// through the delimiter so their suffix can never become a second request.
serve :: proc(s: ^Server) -> int {
	line := make([]u8, 256 << 10)
	defer delete(line)
	buf: [8192]u8
	at := 0
	for {
		n, err := os.read(os.stdin, buf[:])
		for c in buf[:n] {
			if c != '\n' {
				if at < len(line) {line[at] = c}
				at = min(at + 1, len(line) + 1)
				continue
			}
			if at >
			   len(
				   line,
			   ) {fmt.println(rpc_error("null", -32600, "Request exceeds 256 KiB"))} else if at > 0 {
				reply := handle(s, string(line[:at]))
				if reply != "" {fmt.println(reply)}
			}
			at = 0
			free_all(context.temp_allocator)
		}
		if err == .EOF || n == 0 && err == nil {return 0}
		if err != nil {return 1}
	}
}

// Reject extreme nesting before the recursive JSON decoder sees it. The
// decoder still validates syntax. Brackets inside escaped strings are text.
bounded_depth :: proc(line: string) -> bool {
	depth := 0
	quoted, escaped := false, false
	for c in transmute([]u8)line {
		if quoted {
			if escaped {escaped = false; continue}
			if c == '\\' {escaped = true}
			if c == '"' {quoted = false}
			continue
		}
		switch c {
		case '"':
			quoted = true
		case '{', '[':
			depth += 1
			if depth > 32 {return false}
		case '}', ']':
			depth -= 1
			if depth < 0 {return false}
		}
	}
	return depth == 0 && !quoted
}
