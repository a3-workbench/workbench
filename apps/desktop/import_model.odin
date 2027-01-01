// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/model"
import "core:fmt"
import "core:os"
import "core:strings"
import "core:thread"
import sdl "vendor:sdl3"

Model_Import :: struct {
	active, obj, complete:   bool,
	source, output, message: string,
	fields:                  [2]Attribute_Input,
	focus:                   int,
	worker:                  ^thread.Thread,
	job:                     Import_Job,
}

Import_Job :: struct {
	options: model.Options,
	code:    int,
	message: string,
}

importer: Model_Import

close_import :: proc() {
	if !importer.active {return}
	if importer.worker != nil {
		thread.join(importer.worker)
		thread.destroy(importer.worker)
	}
	if desk.window != nil {_ = sdl.StopTextInput(desk.window)}
	for field in importer.fields {delete(field.data)}
	delete(importer.source)
	delete(importer.output)
	importer = {}
}

import_output :: proc(path: string) -> string {
	ext := os.ext(path)
	if !strings.equal_fold(ext, ".obj") && !strings.equal_fold(ext, ".fbx") {return ""}
	stem := path[:len(path) - len(ext)]
	for i in 0 ..< 1000 {
		out := fmt.tprintf("%s.p3d", stem) if i == 0 else fmt.tprintf("%s-%d.p3d", stem, i)
		if !os.exists(out) {return strings.clone(out)}
	}
	return ""
}

import_blocked :: proc(v: ^Preview) -> bool {
	return(
		map_dirty(v.scene) ||
		v.texture_dirty ||
		v.mod.job.running ||
		v.scene.dragging ||
		attributes_open() ||
		len(sculpt.changes) > 0 ||
		len(script_view.blocks) > 0 ||
		(v.sound.active && v.sound.edit != {}) \
	)
}

open_import :: proc(v: ^Preview, path: string) {
	if importer.active {return}
	if import_blocked(v) {
		v.status = "Finish or save your current work before importing a model."
		return
	}
	if !os.is_file(path) {v.status = "Choose an OBJ or FBX file."; return}
	output := import_output(path)
	if output == "" {v.status = "Cannot choose a free P3D filename."; return}
	stop_input()
	importer = {
		active = true,
		source = strings.clone(path),
		output = output,
		obj    = strings.equal_fold(os.ext(path), ".obj"),
	}
	if desk.window != nil {_ = sdl.StartTextInput(desk.window)}
}

// The UI owns the source, destination and input strings. While conversion
// is running the fields are locked and the modal cannot be dismissed.
convert_import :: proc(job: ^Import_Job) {
	job.code, job.message = model.convert(job.options)
}

start_import :: proc() {
	m := &importer
	if !m.active || m.worker != nil || m.complete {return}
	tex, mat := string(m.fields[0].data[:]), string(m.fields[1].data[:])
	if tex != "" && !model.valid_reference(tex, ".paa") {
		m.message = "Enter an addon-relative PAA path."
		return
	}
	if mat != "" && !model.valid_reference(mat, ".rvmat") {
		m.message = "Enter an addon-relative RVMAT path."
		return
	}
	if model.find_blender() ==
	   "" {m.message = "Install Blender on PATH or set A3WB_BLENDER."; return}
	m.job = {
		options = {source = m.source, output = m.output, texture = tex, material = mat},
	}
	m.message = "Converting with Blender..."
	m.worker = thread.create_and_start_with_poly_data(&m.job, convert_import)
}

poll_import :: proc() {
	m := &importer
	if m.worker == nil || !thread.is_done(m.worker) {return}
	thread.join(m.worker)
	thread.destroy(m.worker)
	m.worker = nil
	m.complete = m.job.code == 0
	m.message = "Created an editable P3D with one visual LOD." if m.complete else m.job.message
}

preview_import :: proc(v: ^Preview) {
	m := &importer
	if (!m.complete && !m.obj) || m.worker != nil {return}
	if import_blocked(
		v,
	) {m.message = "Finish your current edits before opening a preview."; return}
	path := m.output if m.complete else m.source
	if !open_model(v, path) {m.message = v.status; return}
	close_import()
}

import_text :: proc(value: string) {
	if strings.contains_any(value, "\r\n") {return}
	if !attribute_replace(&importer.fields[importer.focus], value, 255) {
		importer.message = "Use a path up to 255 bytes."
	} else {importer.message = ""}
}

import_keys :: proc(key: sdl.KeyboardEvent) {
	m := &importer
	if key.scancode == .ESCAPE {close_import(); return}
	if m.complete {return}
	field := &m.fields[m.focus]
	if key.mod & sdl.KMOD_CTRL != {} {
		#partial switch key.scancode {
		case .A:
			field.mark = 0; field.caret = len(field.data)
		case .V:
			paste := sdl.GetClipboardText()
			if paste != nil {import_text(string(cstring(paste))); sdl.free(paste)}
		}
		return
	}
	#partial switch key.scancode {
	case .TAB, .RETURN:
		m.focus = 1 - m.focus
	case .BACKSPACE, .DELETE:
		if field.mark == field.caret {
			field.mark = attribute_step(
				field,
				field.caret,
				-1 if key.scancode == .BACKSPACE else 1,
			)
		}
		import_text("")
	case .LEFT, .RIGHT, .HOME, .END:
		field.caret = attribute_step(field, field.caret, -1 if key.scancode == .LEFT else 1)
		if key.scancode == .HOME {field.caret = 0}
		if key.scancode == .END {field.caret = len(field.data)}
		if key.mod & sdl.KMOD_SHIFT == {} {field.mark = field.caret}
	}
}

import_event :: proc(v: ^Preview, r: ^sdl.Renderer, e: ^sdl.Event) -> bool {
	if !importer.active {return false}
	if e.type == .QUIT || e.type == .WINDOW_CLOSE_REQUESTED {return false}
	if importer.worker != nil {return true}
	#partial switch e.type {
	case .TEXT_INPUT:
		if !importer.complete {import_text(string(e.text.text))}
	case .KEY_DOWN:
		import_keys(e.key)
	case .MOUSE_MOTION, .MOUSE_BUTTON_DOWN:
		if !sdl.ConvertEventToRenderCoordinates(r, e) {return true}
		if e.type == .MOUSE_MOTION {
			desk.x, desk.y = int(e.motion.x), int(e.motion.y)
		} else if e.button.button == sdl.BUTTON_LEFT {
			desk.x, desk.y = int(e.button.x), int(e.button.y)
			for b, i in import_boxes() {
				if !inside(b) {continue}
				switch i {
				case 0, 1:
					importer.focus = i
				case 2:
					close_import()
				case 3:
					preview_import(v)
				case 4:
					start_import()
				}
				break
			}
		}
	}
	return true
}
