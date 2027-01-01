// SPDX-License-Identifier: MPL-2.0
package mission

import "core:testing"

@(test)
multiline_expression :: proc(t: ^testing.T) {
	expr :: `expression="first" \n "second" \n ""; `
	text, err := move_waypoint(SAMPLE + expr, 42, {12, 1, 30})
	testing.expect_value(t, err, .None)
	if err != .None {return}
	defer delete(text)
	testing.expect_value(t, text, HEAD + "12, /* preserve */ 1.00,30" + TAIL + expr)
	testing.expect_value(t, validate(SAMPLE + `expression="first" \n ;`), .Syntax)
	testing.expect_value(t, validate(SAMPLE + `expression="first" \n 3;`), .Syntax)
}

HEAD ::
	"\xEF\xBB\xBFversion=54;\r\n" +
	`class Mission {
	// No preprocessor directive here: #include "fake.hpp"
	class Entities {
		items=1;
		class Item0 {
			dataType="Layer"; id=1;
			class Entities {
				class Item0 {
					dataType="Group"; id=2;
					class Entities {
						class Item0 {
							class Attributes {note="a ""quote"" // }";};
							position[]={`
TAIL :: `};
							dataType="Waypoint"; id=42;
							extra[]={{1,"a"},{2,"b"}};
						};
						class Item1 {dataType="Waypoint"; id=43; position[]={10,1,30};};
					};
				};
			};
		};
	};
	class Connections {class Link0 {fromID=42; toID=43;};};
};`
SAMPLE :: HEAD + "1e1, /* preserve */ 1.00,30" + TAIL

@(test)
edit_only_changed_coordinates :: proc(t: ^testing.T) {
	text, err := move_waypoint(SAMPLE, 42, {11.5, 1, -3})
	defer delete(text)
	testing.expect_value(t, err, .None)
	testing.expect_value(t, text, HEAD + "11.5, /* preserve */ 1.00,-3" + TAIL)
	testing.expect_value(t, validate(text), .None)
}

@(test)
byte_identical_noop :: proc(t: ^testing.T) {
	text, err := move_waypoint(SAMPLE, 42, {10, 1, 30})
	defer delete(text)
	testing.expect_value(t, err, .None)
	testing.expect_value(t, text, SAMPLE)
}

@(test)
reject_ambiguous_or_invalid :: proc(t: ^testing.T) {
	sources := []string {
		"",
		SAMPLE + "}",
		SAMPLE + "/*",
		SAMPLE + "class Extra {",
		HEAD + "1,2" + TAIL,
		HEAD + "1,2,3,4" + TAIL,
		HEAD + "1,2,bad" + TAIL,
		HEAD + "1,2,3}; id=7; bogus[]={1" + TAIL,
		"class Mission {x=1};",
		"class Mission {a=\"broken;};",
		"class Mission {class Entities {class Item0 {dataType=\"Waypoint\";id=3;};};};",
	}
	for source in sources {
		text, err := move_waypoint(source, 42, {0, 0, 0})
		testing.expect(t, err != .None)
		testing.expect_value(t, text, "")
	}
}

@(test)
unsupported_or_missing :: proc(t: ^testing.T) {
	testing.expect_value(t, validate("#include \"x.hpp\"\n" + SAMPLE), .Unsupported)
	testing.expect_value(t, validate("\x00raP"), .Unsupported)
	testing.expect_value(t, validate("\xff"), .Unsupported)
	_, err := move_waypoint(SAMPLE, 2, {})
	testing.expect_value(t, err, .Not_Found)
	_, err = move_waypoint(SAMPLE, 42, {1e99, 0, 0})
	testing.expect_value(t, err, .Invalid_Position)
}

@(test)
reject_incomplete_document :: proc(t: ^testing.T) {
	source := SAMPLE
	for end in 0 ..< len(source) {
		testing.expect(t, validate(source[:end]) != .None)
	}
}

@(test)
reject_duplicate_ids_and_directives :: proc(t: ^testing.T) {
	duplicate :=
		HEAD + "0,1,2}; id=42; dataType=\"Waypoint\"; }; class Item2 {position[]={0,1,2" + TAIL
	testing.expect_value(t, validate(duplicate), .Duplicate)
	testing.expect_value(t, validate(SAMPLE + "\n#ifdef X\n#endif"), .Unsupported)
}
