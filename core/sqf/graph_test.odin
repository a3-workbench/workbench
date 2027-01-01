// SPDX-License-Identifier: MPL-2.0
package sqf

import "core:fmt"
import "core:os"
import "core:strings"
import "core:testing"

@(test)
graph_roundtrip :: proc(t: ^testing.T) {
	g := Graph {
		filename = "radio.sqf",
		audience = .Server,
		entry    = {-40, 26},
		pan      = {300, -450},
	}
	defer delete(g.blocks)
	for spec, kind in library {
		append(&g.blocks, Block{kind, spec.initial})
		g.offsets[len(g.blocks) - 1] = {int(kind), -int(kind)}
	}
	append(&g.blocks, Block{.Log, "  \"quoted\" \\ ü 雨  "})
	text, ok := encode_graph(&g)
	defer delete(text)
	testing.expect(t, ok && strings.contains(text, "Hint_Silent\t"))
	h, valid := decode_graph(text)
	defer destroy_graph(&h)
	testing.expect(t, valid && h.filename == g.filename && h.audience == g.audience)
	testing.expect(t, h.pan == g.pan && h.entry == g.entry && h.offsets == g.offsets)
	testing.expect(t, len(h.blocks) == len(g.blocks))
	for b, i in h.blocks {testing.expect(t, b == g.blocks[i])}
}

@(test)
graph_rejects_invalid :: proc(t: ^testing.T) {
	header := "A3GRAPH\t1\tClient\ta.sqf\t0\t0\t0\t0\t1\n"
	for body in ([]string{"", "Bad\t0\t0\tHi\n", "Log\t0\t-99999\tHi\n", "Log\t0\t0\tA\tB\n", "Log\t0\t0\tHi", "Log\t0\t0\tHi\n\n", "Log\t0\t0\t\x00\n"}) {
		graph, ok := decode_graph(fmt.tprintf("%s%s", header, body))
		destroy_graph(&graph)
		testing.expect(t, !ok)
	}
	for name in ([]string{"../a.sqf", "a/b.sqf", "a\\b.sqf", "COM1.sqf", "C:x.sqf", "a.sqf.sqf"}) {
		text := fmt.tprintf("A3GRAPH\t1\tAll\t%s\t0\t0\t0\t0\t0\n", name)
		graph, ok := decode_graph(text)
		destroy_graph(&graph)
		testing.expect(t, !ok)
	}
}

@(test)
graph_revisions :: proc(t: ^testing.T) {
	dir, err := os.mkdir_temp("", "graphs-*", context.allocator)
	testing.expect(t, err == nil)
	if err != nil {return}
	defer delete(dir)
	defer _ = os.remove_all(dir)
	path := fmt.tprintf("%s/mission.sqm", dir)
	testing.expect(t, os.write_entire_file(path, []u8{1}) == nil)
	g := Graph {
		filename = "draft.sqf",
		audience = .Client,
	}
	defer delete(g.blocks)
	append(&g.blocks, Block{.Repeat, ""})
	first, ok := save_graph(path, &g)
	defer delete(first)
	testing.expect(t, ok && first == "draft.a3graph")
	g.blocks[0].value = "4"
	second, saved := save_graph(path, &g)
	defer delete(second)
	testing.expect(t, saved && second == "draft-2.a3graph")
	h, loaded := load_graph(fmt.tprintf("%s/%s", dir, first))
	defer destroy_graph(&h)
	testing.expect(t, loaded && len(h.blocks) == 1 && h.blocks[0].value == "")
}

@(test)
graph_version_and_limits :: proc(t: ^testing.T) {
	for prefix in ([]string{"A3GRAPH\t2\tClient", "A3GRAPH\t1\tUnknown", "sqm\t1\tAll"}) {
		graph, ok := decode_graph(fmt.tprintf("%s\ta.sqf\t0\t0\t0\t0\t0\n", prefix))
		destroy_graph(&graph)
		testing.expect(t, !ok)
	}
	g := Graph {
		filename = "mission.sqf",
	}
	defer delete(g.blocks)
	for _ in 0 ..< 129 {append(&g.blocks, Block{.Hint, "text"})}
	text, ok := encode_graph(&g)
	defer delete(text)
	testing.expect(t, !ok)
}
