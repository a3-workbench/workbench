// SPDX-License-Identifier: MPL-2.0
package model

import "core:fmt"
import "core:os"
import "core:strings"

Options :: struct {
	source, output:    string,
	texture, material: string,
}

valid_reference :: proc(name, suffix: string) -> bool {
	if len(name) > 255 || !strings.equal_fold(os.ext(name), suffix) {return false}
	start := 0
	for i := 0; i <= len(name); i += 1 {
		if i == len(name) || name[i] == '/' || name[i] == '\\' {
			part := name[start:i]
			if part == "" || part == ".." || part == "." {return false}
			start = i + 1
		} else if name[i] < 32 || name[i] > 126 || name[i] == ':' || name[i] == '"' {
			return false
		}
	}
	return true
}

parse :: proc(args: []string) -> (Options, bool) {
	if len(args) < 2 || len(args) % 2 != 0 {return {}, false}
	input := os.ext(args[0])
	if !strings.equal_fold(input, ".obj") && !strings.equal_fold(input, ".fbx") {return {}, false}
	if !strings.equal_fold(os.ext(args[1]), ".p3d") {return {}, false}
	opts := Options {
		source = args[0],
		output = args[1],
	}
	for i := 2; i < len(args); i += 2 {
		value := args[i + 1]
		switch args[i] {
		case "--texture":
			if opts.texture != "" || !valid_reference(value, ".paa") {return {}, false}
			opts.texture = value
		case "--material":
			if opts.material != "" || !valid_reference(value, ".rvmat") {return {}, false}
			opts.material = value
		case:
			return {}, false
		}
	}
	return opts, true
}

find_blender :: proc() -> string {
	override := os.get_env("A3WB_BLENDER", context.temp_allocator)
	if override != "" {
		if os.is_absolute_path(override) && os.is_file(override) {return override}
		return ""
	}
	env := os.get_env("PATH", context.temp_allocator)
	dirs, err := os.split_path_list(env, context.temp_allocator)
	if err != nil {return ""}
	name := "blender.exe" when ODIN_OS == .Windows else "blender"
	for dir in dirs {
		if !os.is_absolute_path(dir) {continue}
		path, join_err := os.join_path({dir, name}, context.temp_allocator)
		if join_err == nil && os.is_file(path) {return path}
	}
	return ""
}

convert :: proc(opts: Options) -> (int, string) {
	if !os.is_file(opts.source) {return 1, "model input must be a regular file"}
	if os.exists(opts.output) {return 1, "choose a new output file"}
	blender := find_blender()
	if blender == "" {
		return 127, "install Blender on PATH or set A3WB_BLENDER to its absolute executable path"
	}
	tmp, err := os.make_directory_temp("", "a3wb-model-", context.temp_allocator)
	if err != nil {return 1, "could not create temporary folder"}
	defer os.remove_all(tmp)
	worker := fmt.tprintf("%s/export_mlod.py", tmp)
	if os.write_entire_file(worker, #load("export_mlod.py", string)) != nil {
		return 1, "could not prepare Blender exporter"
	}
	command := []string {
		blender,
		"--background",
		"--factory-startup",
		"--disable-autoexec",
		"--python-exit-code",
		"1",
		"--python",
		worker,
		"--",
		opts.source,
		opts.output,
	}
	cmd := make([dynamic]string, 0, 15, context.temp_allocator)
	append(&cmd, ..command)
	if opts.texture != "" {append(&cmd, "--texture", opts.texture)}
	if opts.material != "" {append(&cmd, "--material", opts.material)}
	child, start_err := os.process_start(
		{command = cmd[:], stdout = os.stdout, stderr = os.stderr},
	)
	if start_err != nil {return 126, "cannot start Blender"}
	state, wait_err := os.process_wait(child)
	if wait_err != nil || !state.exited || state.signal != 0 || state.exit_code != 0 {
		return 1, "Blender conversion failed"
	}
	if !os.is_file(opts.output) {return 1, "Blender did not create a P3D file"}
	output, open_err := os.open(opts.output)
	if open_err != nil {return 1, "could not read Blender output"}
	defer os.close(output)
	header: [12]byte
	n, read_err := os.read_full(output, header[:])
	if read_err != nil ||
	   n != len(header) ||
	   string(header[:]) != "MLOD\x01\x01\x00\x00\x01\x00\x00\x00" {
		return 1, "invalid single-LOD MLOD header"
	}
	return 0, ""
}
