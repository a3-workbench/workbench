// SPDX-License-Identifier: MPL-2.0
package dialog

import "core:fmt"
import "core:strconv"
import "core:strings"

Header :: "A3WB-DIALOG 1"
Named_Header :: "A3WB-DIALOG 2"

serialize :: proc(doc: ^Layout) -> string {
	b: strings.Builder
	if validation_error(doc) != "" {return ""}
	if doc.name_length == 0 && doc.idd == 0 {fmt.sbprintln(&b, Header)} else {
		fmt.sbprintf(&b, "%s\t%s\t%d\n", Named_Header, display_name(doc), display_id(doc))
	}
	for i in 0 ..< doc.count {
		w := &doc.items[i]
		fmt.sbprintf(
			&b,
			"%d\t%d\t%d\t%d\t%d\t%d\t%s\n",
			int(w.kind),
			w.id,
			w.x,
			w.y,
			w.w,
			w.h,
			label(w),
		)
	}
	return strings.to_string(b)
}

decode :: proc(source: string) -> (Layout, bool) {
	if len(source) > 8192 {return {}, false}
	lines := strings.split(source, "\n")
	defer delete(lines)
	doc: Layout
	if len(lines) < 2 ||
	   lines[len(lines) - 1] != "" ||
	   len(lines) > len(doc.items) + 2 {return {}, false}
	if lines[0] != Header {
		fields := strings.split(lines[0], "\t")
		defer delete(fields)
		if len(fields) != 3 ||
		   fields[0] != Named_Header ||
		   !set_display_name(&doc, fields[1]) ||
		   !set_display_id(&doc, fields[2]) {return {}, false}
	}
	for line in lines[1:len(lines) - 1] {
		w, ok := parse_widget(line)
		if !ok {return {}, false}
		for n in 0 ..< doc.count {if doc.items[n].id == w.id {return {}, false}}
		doc.items[doc.count] = w
		doc.count += 1
	}
	return doc, true
}

parse_widget :: proc(line: string) -> (Widget, bool) {
	fields := strings.split(line, "\t")
	defer delete(fields)
	if len(fields) != 7 {return {}, false}
	data: [6]int
	for s, i in fields[:6] {
		if s == "" || len(s) > 5 {return {}, false}
		for c in s {if c < '0' || c > '9' {return {}, false}}
		v, ok := strconv.parse_int(s, 10)
		if !ok {return {}, false}
		data[i] = v
	}
	if data[0] > int(Kind.Edit) || data[1] < 1000 {return {}, false}
	w := Widget {
		kind = Kind(data[0]),
		id   = data[1],
		x    = data[2],
		y    = data[3],
		w    = data[4],
		h    = data[5],
	}
	if w.w < 4 ||
	   w.h < 2 ||
	   w.x + w.w > Width ||
	   w.y + w.h > Height ||
	   !set_label(&w, fields[6]) {return {}, false}
	return w, true
}

// Emit safe-zone expressions so the same grid spans each player's viewport.
export_hpp :: proc(doc: ^Layout) -> string {
	if validation_error(doc) != "" {return ""}
	b: strings.Builder
	fmt.sbprintln(
		&b,
		"// A3 Workbench dialog\nimport RscText;\nimport RscButton;\nimport RscEdit;",
	)
	fmt.sbprintf(&b, "class %s", display_name(doc))
	fmt.sbprintln(&b, " {")
	fmt.sbprintf(&b, "    idd = %d;\n", display_id(doc))
	fmt.sbprintln(&b, "    movingEnable = 0;\n    class controls {")
	for i in 0 ..< doc.count {
		w := &doc.items[i]
		fmt.sbprintf(&b, "        class Control%d : %s", w.id, Base[w.kind])
		fmt.sbprintln(&b, " {")
		fmt.sbprintf(&b, "            idc = %d;\n            text = \"%s\";\n", w.id, label(w))
		fmt.sbprintf(&b, "            x = \"safeZoneX + safeZoneW * %d / %d\";\n", w.x, Width)
		fmt.sbprintf(&b, "            y = \"safeZoneY + safeZoneH * %d / %d\";\n", w.y, Height)
		fmt.sbprintf(&b, "            w = \"safeZoneW * %d / %d\";\n", w.w, Width)
		fmt.sbprintf(&b, "            h = \"safeZoneH * %d / %d\";\n", w.h, Height)
		fmt.sbprintln(&b, "        };")
	}
	fmt.sbprintln(&b, "    };\n};")
	return strings.to_string(b)
}
