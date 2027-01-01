// SPDX-License-Identifier: MPL-2.0
package scene

import "../mission"
import "core:strings"
import "core:testing"

@(test)
route_roundtrip :: proc(t: ^testing.T) {
	source :: `version=54; class EditorData{class ItemIDProvider{nextID=9;};};
	class Mission{class Entities{items=1; class Item0{dataType="Group"; class Entities{items=1;
	class Item0{dataType="Object";id=8;type="Test";};};id=2;};};};`
	c := mission.Route_Change {
		group    = 2,
		id       = -1,
		position = {1.25, 3, 4.5},
		values   = {"Move", "", "", ""},
	}
	out, ok := with_waypoint(source, c)
	defer delete(out)
	testing.expect(t, ok && strings.contains(out, "nextID=10;"))
	c.id = 9
	c.values = {"SeekAndDestroy", "FULL", "AWARE", "LINE"}
	res, valid := with_waypoint(out, c)
	defer delete(res)
	testing.expect(t, valid)
	points, err := read(res)
	defer delete(points)
	testing.expect(t, err == .None && len(points) == 1 && points[0].position == c.position)
	c.group = 8
	_, bad := with_waypoint(res, c)
	testing.expect(t, !bad)
}
