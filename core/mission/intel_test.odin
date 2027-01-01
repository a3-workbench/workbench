// SPDX-License-Identifier: MPL-2.0
package mission

import "core:strings"
import "core:testing"

@(test)
intel_text_roundtrip :: proc(t: ^testing.T) {
	for source in ([]string{"class Mission {};", "class Mission {class Intel {hour=8;minute=-9;/* keep */forecastRain=0.2;};};"}) {
		set, ok := read_intel(source)
		testing.expect(t, ok)
		if strings.contains(source, "-9") {testing.expect(t, set.hour == 7 && set.minute == 51)}
		copy, unchanged := with_intel(source, set)
		defer delete(copy)
		testing.expect(t, unchanged && copy == source)
		set.year = 2024
		set.month = 2
		set.day = 29
		set.hour = 12
		set.rain = 0.6
		set.wind = 0.3
		updated, success := with_intel(source, set)
		defer delete(updated)
		testing.expect(
			t,
			success &&
			strings.contains(updated, "rainForced=1;") &&
			strings.contains(updated, "windForced=1;"),
		)
		if strings.contains(
			source,
			"-9",
		) {testing.expect(t, strings.contains(updated, "/* keep */forecastRain=0.2;"))}
		set.year = 2025
		bad, valid := with_intel(source, set)
		defer delete(bad)
		testing.expect(t, !valid)
	}
	for source in ([]string{"class Mission {class Intel{hour=1;Hour=2;};};", "class Mission {class Intel {};class Intel {};};", "class Mission {class Intel {day=0;};};"}) {
		_, ok := read_intel(source)
		testing.expect(t, !ok)
	}
}
