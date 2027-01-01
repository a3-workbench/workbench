// SPDX-License-Identifier: MPL-2.0
package sqf

import "core:fmt"
import "core:os"
import "core:testing"

@(test)
scripts_are_literal :: proc(t: ^testing.T) {
	steps := [2]Block{{.Wait, "1.5"}, {.Hint, `hello"; exitWith {}; //`}}
	out, ok := generate(steps[:], .Client)
	defer delete(out)
	testing.expect(t, ok)
	testing.expect_value(
		t,
		out,
		"if (!hasInterface) exitWith {};\nsleep 1.5;\nhint \"hello\"\"; exitWith {}; //\";\n",
	)
	for step in ([]Block{{.Chat, "a\nb"}, {.Wait, "0;exitWith {}"}, {.Hour, "24"}, {.Fog, "1.5"}, {.Rain, "nan"}, {.Overcast, "-0.2"}}) {
		testing.expect(t, !valid(step))
	}
}

@(test)
export_new_only :: proc(t: ^testing.T) {
	dir, err := os.mkdir_temp("", "sqf-*", context.allocator)
	testing.expect(t, err == nil)
	if err != nil {return}
	defer delete(dir)
	defer _ = os.remove_all(dir)
	path := fmt.tprintf("%s/mission.sqm", dir)
	testing.expect(t, os.write_entire_file(path, []u8{1}) == nil)
	steps := [1]Block{{.Log, "test"}}
	for name in ([]string{"../test.sqf", "a/b.sqf", "output.txt", "a.b.sqf"}) {
		testing.expect(t, !export_file(path, name, steps[:], .All))
	}
	testing.expect(t, export_file(path, "test.sqf", steps[:], .All))
	testing.expect(t, !export_file(path, "test.sqf", steps[:], .All))
}

@(test)
nested_flow :: proc(t: ^testing.T) {
	blocks := []Block {
		{.If_Flag, `ready"`},
		{.Repeat, "3"},
		{.Wait, "1.25"},
		{.End, ""},
		{.Else, ""},
		{.Log, "Pending"},
		{.End, ""},
	}
	code, ok := generate(blocks, .All)
	defer delete(code)
	testing.expect(t, ok)
	testing.expect_value(
		t,
		code,
		`if ((missionNamespace getVariable ["ready""", false]) isEqualTo true) then {
    for "_a3wbIndex" from 1 to 3 do {
        sleep 1.25;
    };
} else {
    diag_log "Pending";
};
`,
	)
	for malformed in ([][]Block{{{.Else, ""}}, {{.Repeat, "5"}}, {{.Repeat, "3"}, {.Else, ""}, {.End, ""}}, {{.If_Day, ""}, {.Else, ""}, {.Else, ""}, {.End, ""}}, {{.End, ""}}, {{.Repeat, "2"}, {.Repeat, "2"}, {.End, ""}, {.End, ""}}}) {
		out, valid := generate(malformed, .Server)
		defer delete(out)
		testing.expect(t, !valid)
	}
}

@(test)
all_templates :: proc(t: ^testing.T) {
	for spec, k in library {
		testing.expect(t, len(spec.label) > 0 && valid({k, spec.initial}))
		if k == .Else || k == .End {continue}
		steps := [2]Block{{k, spec.initial}, {.End, ""}}
		code, ok := generate(steps[:2 if starts_scope(k) else 1], .Server)
		defer delete(code)
		testing.expect(t, ok)
	}
	for bad in ([]Block{{.End, "code"}, {.Repeat, "1.2"}, {.Repeat, "101"}, {.If_Players, "0"}, {.If_Time, "24"}, {.Play_Sound, ""}, {.Wait_Flag, " "}, {.Timescale, "0"}}) {
		testing.expect(t, !valid(bad))
	}
}
