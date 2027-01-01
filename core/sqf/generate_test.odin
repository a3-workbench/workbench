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
