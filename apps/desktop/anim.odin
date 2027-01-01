// SPDX-License-Identifier: MPL-2.0
package main

import "core:fmt"
import "core:os"
import "core:strings"
import sdl "vendor:sdl3"

Anim_Kind :: enum {
	Stand,
	Kneel,
	Prone,
	Sit,
	Wait,
	Reset,
	Custom,
}
Anim_Field :: enum {
	None,
	Target,
	Move,
}
Anim_Cue :: struct {
	kind:     Anim_Kind,
	move:     string,
	duration: int,
	instant:  bool,
}

anim_presets := [Anim_Kind]string {
	.Stand  = "AmovPercMstpSrasWrflDnon",
	.Kneel  = "AmovPknlMstpSrasWrflDnon",
	.Prone  = "AmovPpneMstpSrasWrflDnon",
	.Sit    = "AmovPsitMstpSlowWrflDnon",
	.Wait   = "",
	.Reset  = "",
	.Custom = "Stand",
}
anim_labels := [Anim_Kind]string {
	.Stand  = "Standing",
	.Kneel  = "Kneeling",
	.Prone  = "Prone",
	.Sit    = "Seated",
	.Wait   = "Wait",
	.Reset  = "Reset pose",
	.Custom = "Custom move",
}

Anim_Editor :: struct {
	active, playing, loop, dragging: bool,
	last:                            u64,
	elapsed, selected:               int,
	field:                           Anim_Field,
	target, move:                    Attribute_Panel,
	cues:                            [dynamic]Anim_Cue,
	status:                          string,
}

anim_editor: Anim_Editor

anim_focus :: proc(a: ^Anim_Editor, field: Anim_Field) {
	a.field = field
	if desk.window == nil {return}
	if field ==
	   .None {_ = sdl.StopTextInput(desk.window)} else {_ = sdl.StartTextInput(desk.window)}
}

hide_anim :: proc() {
	a := &anim_editor
	anim_focus(a, .None)
	a.active, a.playing, a.dragging = false, false, false
}

close_anim :: proc() {
	if anim_editor.active {hide_anim()}
	anim_destroy(&anim_editor)
}

anim_destroy :: proc(a: ^Anim_Editor) {
	for c in a.cues {delete(c.move)}
	delete(a.cues)
	delete(a.target.editor.data)
	delete(a.move.editor.data)
	a^ = {}
}

open_anim :: proc(v: ^Preview) {
	stop_input()
	a := &anim_editor
	if len(a.target.editor.data) == 0 {script_input(&a.target.editor, "player")}
	if len(a.cues) == 0 {
		anim_add(a, .Stand)
		anim_add(a, .Kneel)
		anim_add(a, .Prone)
		anim_select(a, 0)
	}
	a.active = true
	a.status = ""
}

anim_total :: proc(a: ^Anim_Editor) -> int {
	total := 0
	for c in a.cues {total += c.duration}
	return total
}

anim_at :: proc(a: ^Anim_Editor, time: int) -> (index, progress: int) {
	start := 0
	for c, i in a.cues {
		if time < start + c.duration ||
		   i == len(a.cues) - 1 {return i, clamp(time - start, 0, c.duration)}
		start += c.duration
	}
	return -1, 0
}

anim_tick :: proc(a: ^Anim_Editor, now: u64) {
	if !a.playing {return}
	total := anim_total(a)
	if total == 0 {a.playing = false; return}
	a.elapsed += int(now - a.last)
	a.last = now
	if a.elapsed >= total {
		if a.loop {a.elapsed %= total} else {a.elapsed = total; a.playing = false}
	}
}

anim_select :: proc(a: ^Anim_Editor, index: int) {
	a.selected = clamp(index, 0, max(0, len(a.cues) - 1))
	a.elapsed = 0
	a.playing = false
	for cue, i in a.cues {
		if a.selected == i {script_input(&a.move.editor, cue.move); break}
		a.elapsed += cue.duration
	}
}

anim_add :: proc(a: ^Anim_Editor, kind: Anim_Kind) {
	if len(a.cues) >= 48 {a.status = "Maximum 48 clips."; return}
	append(
		&a.cues,
		Anim_Cue {
			kind,
			strings.clone(anim_presets[kind]),
			2000,
			kind == .Reset || len(a.cues) == 0,
		},
	)
	anim_select(a, len(a.cues) - 1)
}

anim_order :: proc(a: ^Anim_Editor, d: int) {
	if len(a.cues) == 0 {return}
	i := a.selected
	if d == 0 {
		delete(a.cues[i].move)
		ordered_remove(&a.cues, i)
		anim_select(a, i)
	} else {
		j := clamp(i + d, 0, len(a.cues) - 1)
		a.cues[i], a.cues[j] = a.cues[j], a.cues[i]
		anim_select(a, j)
	}
}

anim_identifier :: proc(value: string) -> bool {
	if len(value) == 0 || len(value) > 160 {return false}
	for ch, i in value {
		if ch == '_' ||
		   ch >= 'A' && ch <= 'Z' ||
		   ch >= 'a' && ch <= 'z' ||
		   i > 0 && ch >= '0' && ch <= '9' {continue}
		return false
	}
	return true
}

// Use literal mission-namespace keys. Never accept raw SQF expressions as
// targets. Delays express queue timing rather than animation file lengths.
anim_sqf :: proc(a: ^Anim_Editor) -> (string, bool) {
	target := string(a.target.editor.data[:])
	if !anim_identifier(target) || len(a.cues) == 0 {return "", false}
	for c in a.cues {
		if c.duration < 100 || c.duration > 60000 {return "", false}
		if c.kind != .Reset && c.kind != .Wait && !anim_identifier(c.move) {return "", false}
	}
	b := strings.builder_make()
	if target == "player" {
		strings.write_string(&b, "private _actor = player;\n")
	} else {
		fmt.sbprintf(
			&b,
			"private _actor = missionNamespace getVariable [\"%s\", objNull];\n",
			target,
		)
	}
	strings.write_string(&b, "if (isNull _actor || {!local _actor}) exitWith {};\n")
	for c in a.cues {
		if c.kind == .Reset {
			strings.write_string(&b, "_actor switchMove \"\";\n")
		} else if c.kind != .Wait {
			cmd := "switchMove" if c.instant else "playMove"
			fmt.sbprintf(&b, "_actor %s \"%s\";\n", cmd, c.move)
		}
		fmt.sbprintf(&b, "sleep %d.%03d;\n", c.duration / 1000, c.duration % 1000)
	}
	return strings.to_string(b), true
}

anim_export :: proc(path, code: string) -> bool {
	if !strings.equal_fold(os.ext(path), ".sqm") || !os.is_file(path) {return false}
	dir := os.dir(path)
	if dir == "" {dir = "."}
	for i in 1 ..= 999 {
		file := fmt.tprintf("%s/animation-%d.sqf", dir, i)
		f, err := os.open(file, {.Create, .Write, .Excl})
		if err == .Exist {continue}
		if err != nil {return false}
		n, status := os.write_string(f, code)
		closed := os.close(f)
		if status != nil || n != len(code) || closed != nil {_ = os.remove(file); return false}
		notify(.Info, fmt.tprintf("Saved %s", os.base(file)))
		return true
	}
	return false
}
