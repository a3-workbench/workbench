// SPDX-License-Identifier: MPL-2.0
package mission

import "core:strings"
import "core:testing"

@(test)
duplicate_group_member :: proc(t: ^testing.T) {
	source :: `version=54;
class EditorData {class ItemIDProvider {nextID=80;};};
class Mission {
	class Entities {
		items=2;
		class Item0 {
			dataType="Group";
			id=3;
			class Entities {
				items=1;
				class Item0 {
					id=6;
					dataType="Object";
					class PositionInfo {position[]={10,20,30};angles[]={1,2,3};};
					class Attributes {init="script";player="PLAY CDG";};
					type="Sample_Unit";
				};
			};
		};
		class Item1 {dataType="Marker";position[]={40,50,60};id=7;name="test";};
	};
};`
	output, ok := duplicate(source, 6, 1, {90, 0, 99})
	defer delete(output)
	testing.expect(t, ok)
	if !ok {return}
	points, err := map_entities(output)
	defer delete(points)
	testing.expect(t, err == .None && len(points) == 3)
	if len(points) != 3 {return}
	testing.expect(t, points[0].id == 6 && points[1].id == 1 && points[2].id == 7)
	testing.expect(t, points[1].position == [3]f64{90, 0, 99})
	testing.expect(t, strings.count(output, `init="script";player="PLAY CDG";`) == 2)
	testing.expect(t, strings.count(output, `angles[]={1,2,3};`) == 2)
	testing.expect(t, strings.contains(output, "nextID=80;"))
	for pair in ([][2]int{{3, 4}, {6, 3}, {6, 6}, {90, 20}, {6, -1}}) {
		bad, valid := duplicate(source, pair[0], pair[1], {})
		defer delete(bad)
		testing.expect(t, !valid)
	}
}
