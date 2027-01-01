// SPDX-License-Identifier: MPL-2.0
package scene

import "core:testing"

@(test)
chapter_cycle :: proc(t: ^testing.T) {
	for original in ([]string{TEXT, BINARY}) {
		for index in 1 ..< 4 {
			active, created, ok := activate_section(original, index)
			defer delete(active)
			testing.expect(t, created && ok)
			if !ok {return}
			items, status := read(active)
			defer delete(items)
			testing.expect(t, len(items) == 0 && status == .None)
			restored, saved := restore_section(active, index)
			defer delete(restored)
			testing.expect(t, saved)
			main, err := read(restored)
			defer delete(main)
			testing.expect(t, err == .None && len(main) == (1 if is_binary(original) else 2))
			again, new_section, opened := activate_section(restored, index)
			defer delete(again)
			testing.expect(t, opened && !new_section && again == active)
		}
	}
}

@(test)
chapter_preservation :: proc(t: ^testing.T) {
	source :: `// class OutroLoose
class Intro {class Entities {class Item0 {dataType="Marker";id=9;position[]={1,2,3};};};};
class Mission {name="class Intro"; class Custom {class Intro {};};};`
	active, created, ok := activate_section(source, 1)
	defer delete(active)
	testing.expect(t, ok && !created)
	restored, valid := restore_section(active, 1)
	defer delete(restored)
	testing.expect(t, valid && restored == source)
	for bad in ([]string{"class Mission {};class Intro {};class Intro {};", BINARY[:20], "bad"}) {
		result, _, accepted := activate_section(bad, 1)
		defer delete(result)
		testing.expect(t, !accepted)
	}
}
