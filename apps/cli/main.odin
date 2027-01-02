// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/pbo"
import "../../core/workspace"
import "core:fmt"
import "core:os"

main :: proc() {
	if len(os.args) >= 2 && os.args[1] == "merge" {os.exit(merge_mission(os.args[2:]))}
	if len(os.args) == 3 && os.args[1] == "graph" {os.exit(run_graph(os.args[2]))}
	if len(os.args) >= 2 && os.args[1] == "mcp" {os.exit(run_mcp(os.args[2:]))}
	if len(os.args) >= 2 && os.args[1] == "new" {os.exit(run_project(os.args[2:]))}
	if len(os.args) >= 2 && os.args[1] == "audio" {os.exit(run_audio(os.args[2:]))}
	if len(os.args) >= 2 && os.args[1] == "publish" {os.exit(run_publish(os.args[2:]))}
	if len(os.args) >= 2 && os.args[1] == "model" {
		os.exit(run_model(os.args[2:]))
	}
	if len(os.args) >= 2 && os.args[1] == "texture" {
		os.exit(run_texture(os.args[2:]))
	}
	if len(os.args) >= 2 && os.args[1] == "wiki" {os.exit(run_wiki(os.args[2:]))}
	if len(os.args) == 3 &&
	   (os.args[1] == "check" || os.args[1] == "build" || os.args[1] == "format") {
		os.exit(run_hemtt(os.args[1], os.args[2]))
	}
	if len(os.args) == 8 && os.args[1] == "move-waypoint" {
		os.exit(move_waypoint(os.args[2:]))
	}
	if len(os.args) == 3 && os.args[1] == "entities" {
		os.exit(list_entities(os.args[2]))
	}
	if len(os.args) == 8 && os.args[1] == "place" {os.exit(place_entity(os.args[2:]))}
	if len(os.args) == 3 && os.args[1] == "new-mission" {os.exit(new_mission(os.args[2]))}
	if len(os.args) == 8 && os.args[1] == "move-entity" {
		os.exit(move_entity(os.args[2:]))
	}
	if len(os.args) == 3 && os.args[1] == "list" {
		index, err := pbo.open(os.args[2])
		if err != "" {
			fmt.eprintln("a3wb:", err)
			os.exit(1)
		}
		defer pbo.destroy(&index)
		for entry in index.entries {
			fmt.println(entry.name)
		}
		return
	}
	if len(os.args) == 3 && os.args[1] == "inspect" {
		if os.is_file(os.args[2]) {os.exit(inspect_mission(os.args[2]))}
		kind := workspace.detect(os.args[2])
		fmt.println(kind)
		if kind == .Unknown {os.exit(1)}
		return
	}
	fmt.println("Usage: a3wb inspect <directory>")
	fmt.println("       a3wb inspect <mission.sqm>")
	fmt.println("       a3wb new <mission|mod|terrain> <name> <parent-folder> [--world ID]")
	fmt.println("       a3wb new-mission <new.sqm>")
	fmt.println("       a3wb place <mission.sqm> <class> <east> <elevation> <north> <new.sqm>")
	fmt.println("       a3wb entities <mission.sqm>")
	fmt.println("       " + merge_usage)
	fmt.println("       a3wb move-entity <mission.sqm> <id> <east> <elevation> <north> <new.sqm>")
	fmt.println("       a3wb texture <source> <new.png|new.paa> [options]")
	fmt.println("       a3wb audio <source.wav> <new.wav|new.ogg> [options]")
	fmt.println(
		"       a3wb publish <content-dir> <new.vdf> --title <title> --preview <image.png|image.jpg> [--id <workshop-id>]",
	)
	fmt.println("       a3wb model <source.obj|source.fbx> <new.p3d> [options]")
	fmt.println("       a3wb graph <source.a3graph>")
	fmt.println("       a3wb format <project>")
	fmt.println("       a3wb mcp --root <directory> [--write] [--addons <directory>]")
	fmt.println("       a3wb check <project>")
	fmt.println("       a3wb build <project>")
	fmt.println("       a3wb wiki [--check | --help]")
	fmt.println("       a3wb list <archive.pbo>")
	fmt.println("       a3wb move-waypoint <mission.sqm> <id> <east> <height> <north> <new.sqm>")
	if len(os.args) != 2 || os.args[1] != "--help" {os.exit(2)}
}
