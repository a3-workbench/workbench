// SPDX-License-Identifier: MPL-2.0
package mission

import "core:strings"
import "core:testing"

@(test)
edit_nested_fields :: proc(t: ^testing.T) {
	source :: `version=54;class Mission{class Entities{items=1;
	class Item0{
		id=2;dataType="Object";
		class PositionInfo {position[]={10,20,30};angles[]={1,2,3};};
		class Attributes {init="a""b"\n"c";class Inventory{itemsList[]={"one","two"};};};
		class CustomAttributes {class Attribute0 {class Value {value=0.125;};};};
	};
};};`
	fields, ok := attributes(source, 2)
	defer destroy_attributes(fields)
	testing.expect(t, ok)
	seen := false
	for field in fields {
		if field.path == "Attributes/init" {seen = field.value == "a\"b\nc"}
	}
	testing.expect(t, seen)
	for pair in ([][2]string{{"Attributes/init", "abc\"test\nxyz"}, {"Attributes/skill", "0.7"}, {"Attributes/Inventory/itemsList[1]", "radio"}, {"CustomAttributes/Attribute0/Value/value", "0.5"}, {"PositionInfo/angles[2]", "0.43"}}) {
		out, valid := set_attribute(source, 2, pair[0], pair[1])
		defer delete(out)
		testing.expect(t, valid && strings.contains(out, "position[]={10,20,30};"))
	}
	for key in ([]string{"id", "dataType", "PositionInfo/position[2]", "Attributes/isPlayable", "Attributes/health"}) {
		out, valid := set_attribute(source, 2, key, "2")
		defer delete(out)
		testing.expect(t, !valid)
	}
}

@(test)
eden_stance :: proc(t: ^testing.T) {
	source :: `version=54;class Mission {class Entities {items=1;class Item0 {
		dataType="Object";type="B_Soldier_F";id=5;position[]={1,2,3};class Attributes {name="Alpha";};
	};};};`
	for value, s in STANCE_VALUES {
		out, ok := set_attribute(source, 5, "Attributes/unitPos", value)
		defer delete(out)
		points, err := map_entities(out)
		defer delete(points)
		testing.expect(t, ok && err == .None && len(points) == 1)
		if len(points) ==
		   1 {testing.expect(t, points[0].stance == s && points[0].label == "Alpha")}
	}
	out, ok := set_attribute(source, 5, "Attributes/unitPos", "sit")
	defer delete(out)
	testing.expect(t, !ok)
}
