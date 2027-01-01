// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/input"
import "core:fmt"
import "core:os"
import "core:strings"
import sdl "vendor:sdl3"

// Only the single installed mission directory name enters the SQF expression.
// User-path missions use the editor's positional mission.sqm argument.
scenario_option :: proc(folder: string, quick := false) -> string {
	if len(folder) < 3 || len(folder) > 180 {return ""}
	dot := strings.last_index_byte(folder, '.')
	if dot < 1 || dot >= len(folder) - 1 {return ""}
	for c in folder {
		if c >= 'a' && c <= 'z' || c >= 'A' && c <= 'Z' || c >= '0' && c <= '9' {continue}
		if c != '_' && c != '-' && c != '.' && c != ' ' {return ""}
	}
	if strings.contains(folder, "..") {return ""}
	if quick {return fmt.tprintf(`-init=playMission['','%s',true]`, folder)}
	return fmt.tprintf(`-init=playMission['','%s']`, folder)
}

game_option :: proc(path: string, addon, proton: bool) -> string {
	if path == "" {return ""}
	for c in path {
		if c < 32 || c == '"' || c == ';' {return ""}
	}
	native, _ := strings.replace_all(path, "/", "\\", context.temp_allocator)
	if proton {
		if path[0] != '/' || strings.contains(path, "\\") {return ""}
		native = fmt.tprintf("Z:%s", native)
	}
	if addon {return fmt.tprintf("-mod=%s", native)}
	return native
}

launch_args :: proc(exe, option: string, steam, flatpak: bool, mod := "") -> []string {
	if option == "" || exe == "" {return nil}
	args := make([]string, 10, context.temp_allocator)
	args[0] = exe
	n := 1
	if flatpak {
		args[1], args[2] = "run", "com.valvesoftware.Steam"
		n += 2
	}
	if steam {
		args[n], args[n + 1] = "-applaunch", "107410"
		n += 2
	}
	args[n], args[n + 1] = "-noLauncher", "-noSplash"
	n += 2
	if mod != "" {
		if !strings.has_prefix(mod, "-mod=") || len(mod) <= 5 {return nil}
		args[n] = mod
		n += 1
	}
	args[n] = option
	return args[:n + 1]
}

@(private)
launch_plan :: proc(option, mod: string) -> ([]string, string) {
	when ODIN_OS == .Windows {
		root := game_folder()
		exe := fmt.tprintf("%s/arma3_x64.exe", root)
		if os.is_absolute_path(root) &&
		   os.is_file(exe) {return launch_args(exe, option, false, false, mod), root}
		base := os.get_env("ProgramFiles(x86)", context.temp_allocator)
		steam := fmt.tprintf("%s/Steam/steam.exe", base)
		if os.is_absolute_path(base) &&
		   os.is_file(steam) {return launch_args(steam, option, true, false, mod), ""}
	} else {
		for path in ([]string{"/usr/bin/steam", "/usr/games/steam", "/usr/bin/flatpak"}) {
			if os.is_file(
				path,
			) {return launch_args(path, option, true, path == "/usr/bin/flatpak", mod), ""}
		}
	}
	return nil, ""
}

// Only called by explicit editor commands. SDL receives a null-terminated
// argv vector, never a shell command or an interpolated launch URL.
@(private)
send_launch :: proc(v: ^Preview, option: string, mod := "") {
	if option == "" {v.status = "Unsupported path or scenario name."; return}
	args, cwd := launch_plan(option, mod)
	if len(args) == 0 {v.status = "Cannot find Arma 3 or Steam."; return}
	buf := make([]cstring, len(args) + 1, context.temp_allocator)
	for arg, i in args {buf[i] = strings.clone_to_cstring(arg, context.temp_allocator)}
	v.status = "Launch failed. Check the game folder and Steam installation."
	props := sdl.CreateProperties()
	if props == 0 {return}
	defer sdl.DestroyProperties(props)
	if !sdl.SetPointerProperty(props, sdl.PROP_PROCESS_CREATE_ARGS_POINTER, raw_data(buf)) ||
	   !sdl.SetBooleanProperty(props, sdl.PROP_PROCESS_CREATE_BACKGROUND_BOOLEAN, true) {return}
	if cwd != "" &&
	   !sdl.SetStringProperty(
			   props,
			   sdl.PROP_PROCESS_CREATE_WORKING_DIRECTORY_STRING,
			   strings.clone_to_cstring(cwd, context.temp_allocator),
		   ) {return}
	process := sdl.CreateProcessWithProperties(props)
	if process == nil {return}
	sdl.DestroyProcess(process)
	v.status = "Launch requested."
}

@(private)
mission_path :: proc(v: ^Preview) -> string {
	m := &v.scene
	if len(m.data) == 0 || !strings.equal_fold(os.base(v.path), "mission.sqm") {
		v.status = "Open the mission.sqm in a scenario folder."
		return ""
	}
	if map_dirty(m^) {v.status = "Save the mission before launching."; return ""}
	disk, ok := input.read(v.path, 32 << 20)
	defer delete(disk)
	encoded, valid := encode_map(m)
	defer delete(encoded)
	if !ok || !valid || string(disk) != encoded {
		v.status = "The editor differs from mission.sqm. Open the version you want to run."
		return ""
	}
	path, err := os.get_absolute_path(v.path, context.temp_allocator)
	if err != nil {v.status = "Cannot resolve the mission path."; return ""}
	return path
}

launch_mission :: proc(v: ^Preview) {
	path := mission_path(v)
	if path != "" {send_launch(v, game_option(path, false, ODIN_OS == .Linux))}
}

scenario_name :: proc(v: ^Preview) -> string {
	path := mission_path(v)
	if path == "" {return ""}
	game := game_folder()
	dir := os.dir(path)
	if game == "" || !strings.equal_fold(os.base(os.dir(dir)), "Missions") {
		v.status = "Play requires an installed scenario in Arma 3/Missions. Use Open in Eden for other folders."
		return ""
	}
	root, err := os.get_absolute_path(game, context.temp_allocator)
	if err != nil || !strings.equal_fold(os.dir(os.dir(dir)), root) {
		v.status = "This scenario is outside the configured Arma 3 installation."
		return ""
	}
	name := os.base(dir)
	if scenario_option(name) ==
	   "" {v.status = "Rename the mission folder using letters, digits, spaces, underscores or hyphens."; return ""}
	return name
}

launch_scenario :: proc(v: ^Preview, addon := "") {
	name := scenario_name(v)
	if name == "" {return}
	if addon == "" {send_launch(v, scenario_option(name)); return}
	mod := scenario_mod(addon, game_folder(), ODIN_OS == .Linux)
	if mod == "" {v.status = "Choose a mod folder with addons or a built HEMTT project."; return}
	send_launch(v, scenario_option(name, true), mod)
}

scenario_mod :: proc(path, game: string, proton: bool) -> string {
	root, err := os.get_absolute_path(path, context.temp_allocator)
	if err != nil || path == "" {return ""}
	if os.is_file(fmt.tprintf("%s/.hemtt/project.toml", root)) {
		root = fmt.tprintf("%s/.hemttout/build", root)
	}
	if !os.is_dir(fmt.tprintf("%s/addons", root)) {return ""}
	// Steam's Proton prefix can expose its game library on a separate drive.
	if os.dir(root) == game && strings.has_prefix(os.base(root), "@") {
		return game_option(os.base(root), true, false)
	}
	return game_option(root, true, proton)
}

launch_mod :: proc(v: ^Preview) {
	root, err := os.get_absolute_path(
		fmt.tprintf("%s/.hemttout/build", v.path),
		context.temp_allocator,
	)
	if err != nil || !os.is_dir(fmt.tprintf("%s/addons", root)) {
		v.status = "Build this addon before launching."
		return
	}
	send_launch(v, game_option(root, true, ODIN_OS == .Linux))
}
