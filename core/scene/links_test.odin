// SPDX-License-Identifier: MPL-2.0
package scene

import "../mission"
import "core:strings"
import "core:testing"

@(test)
sync_connections :: proc(t: ^testing.T) {
	source :: `version=54;class Mission{class Entities{items=2;
	class Item0{dataType="Object";id=1;position[]={1,2,3};};
	class Item1{dataType="Logic";id=2;position[]={4,5,6};};};
	class Connections {class LinkIDProvider {nextID=9;};class Links {items=1;
	class Item0 {linkID=3;item0=1;item1=2;class CustomData {type="Crew";note="keep";};};
	};};};`
	rows, ok := connections(source)
	defer delete(rows)
	testing.expect(t, ok && len(rows) == 1)
	append(&rows, mission.Link{-1, 2, 1, true})
	out, valid := with_connections(source, rows[:])
	defer delete(out)
	testing.expect(t, valid && strings.contains(out, "linkID=9;"))
	if !valid {return}
	trimmed, removed := with_connections(out, rows[:1])
	defer delete(trimmed)
	testing.expect(
		t,
		removed &&
		strings.contains(trimmed, `note="keep"`) &&
		!strings.contains(trimmed, `"Sync"`),
	)
	_, bad := with_connections(source, nil)
	testing.expect(t, !bad)
}
