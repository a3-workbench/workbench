// SPDX-License-Identifier: MPL-2.0
package mission

import "core:strings"

Intel :: struct {
	year, month, day, hour, minute: int,
	overcast, rain, fog, wind:      f64,
}

// Defaults for omitted settings follow the Workbench daylight template.
// Preserve omitted values on disk, so a terrain's own defaults still apply.
Intel_Keys :: [11]string {
	"year",
	"month",
	"day",
	"hour",
	"minute",
	"startWeather",
	"startRain",
	"startFog",
	"startWind",
	"rainForced",
	"windForced",
}
Intel_Values :: [11]f64
Intel_Defaults :: Intel_Values{2035, 7, 6, 12, 0, 0.3, 0, 0, 0.1, 0, 0}

intel_key :: proc(name: string) -> int {
	for field, i in Intel_Keys {if strings.equal_fold(field, name) {return i}}
	return -1
}

intel_valid :: proc(s: Intel) -> bool {
	if s.year < 1 ||
	   s.year > 9999 ||
	   s.month < 1 ||
	   s.month > 12 ||
	   s.hour < 0 ||
	   s.hour > 23 ||
	   s.minute < 0 ||
	   s.minute > 59 {return false}
	days := [12]int{31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31}
	if s.year % 4 == 0 && (s.year % 100 != 0 || s.year % 400 == 0) {days[1] += 1}
	if s.day < 1 || s.day > days[s.month - 1] {return false}
	for x in ([]f64{s.overcast, s.rain, s.fog, s.wind}) {
		if !(x >= 0 && x <= 1) {return false}
	}
	return true
}

intel_settings :: proc(v: Intel_Values) -> (Intel, bool) {
	for i in 0 ..< 5 {x := v[i]
		if !(abs(x) <= 9999) || x != f64(int(x)) {return {}, false}
	}
	s := Intel{int(v[0]), int(v[1]), int(v[2]), int(v[3]), int(v[4]), v[5], v[6], v[7], v[8]}
	// Some Eden missions store a signed minute offset, e.g. 08:-09.
	if s.minute < 0 && s.minute > -60 && s.hour > 0 {
		s.hour -= 1
		s.minute += 60
	}
	return s, intel_valid(s)
}

intel_changes :: proc(raw: Intel_Values, settings: Intel) -> Intel_Values {
	s := settings
	v := Intel_Values {
		f64(s.year),
		f64(s.month),
		f64(s.day),
		f64(s.hour),
		f64(s.minute),
		s.overcast,
		s.rain,
		s.fog,
		s.wind,
		raw[9],
		raw[10],
	}
	if v[6] != raw[6] {v[9] = 1}
	if v[8] != raw[8] {v[10] = 1}
	old, _ := intel_settings(raw)
	if old.hour == s.hour && old.minute == s.minute {v[3], v[4] = raw[3], raw[4]}
	return v
}
