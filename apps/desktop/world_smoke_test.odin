// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/mission"
import "core:fmt"
import "core:os"
import "core:testing"
import sdl "vendor:sdl3"

// Run in isolation via scripts/test-altis.sh. This exercises the normal
// terrain loader, asynchronous WRP reader and SDL software presentation.
@(test)
altis_scene :: proc(t: ^testing.T) {
	root := os.get_env("A3WB_TEST_ALTIS", context.temp_allocator)
	if root == "" {return}
	a := Region{17, 23, 800, 480}
	pixels := make([][4]u8, 840 * 540)
	defer delete(pixels)
	surface := sdl.CreateSurfaceFrom(840, 540, .RGBA32, raw_data(pixels), 840 * 4)
	testing.expect(t, surface != nil)
	if surface == nil {return}
	defer sdl.DestroySurface(surface)
	r := sdl.CreateSoftwareRenderer(surface)
	testing.expect(t, r != nil)
	if r == nil {return}
	defer sdl.DestroyRenderer(r)
	load_altis_texture(r, root)
	defer {
		release_scenery(&scenery)
		if desk.background != nil {sdl.DestroyTexture(desk.background)}
		delete(desk.heights)
		desk.background = nil
		desk.heights = nil
		desk.camera = {}
		desk.x, desk.y = 0, 0
	}
	if desk.background == nil || len(desk.heights) != Relief_Cells * Relief_Cells {
		testing.expect(t, false, "Could not load the Altis satellite and elevation archives.")
		return
	}
	_ = scene_available(&scenery)
	finish_scenery(&scenery)
	if !scene_available(&scenery) || len(scenery.data.world.objects) == 0 {
		testing.expect(t, false, "Could not load Altis objects.")
		return
	}
	v: Preview
	defer delete(v.scene.points)
	desk.camera = Orbit {
		center   = {3893, 13562},
		distance = 165,
		pitch    = 0.56,
		yaw      = 0.38,
	}
	profile_views(&v, r, a)
	perspective(&v, r, a)
	if !sdl.RenderPresent(r) || !scenery.ready {
		testing.expect(t, false, "Initial Kavala frame failed.")
		return
	}
	check_world_pixels(t, a, pixels)
	check_building_placement(t, a)
	stamp := scenery.stamp
	perspective(&v, r, a)
	testing.expect(t, scenery.stamp == stamp, "An unchanged view should reuse the cached scene.")
	check_camera_motion(t, &v, r, a)
	check_placed_model(t, &v, r, a)
	check_world_detail(t, &v, r, a)
	check_actor_models(t, &v, r, a)
	check_building_mesh(t, &scenery)
	check_submerged(t, r, a)
}

check_world_pixels :: proc(t: ^testing.T, a: Region, pixels: [][4]u8) {
	visible, opaque, textures, hit := 0, 0, 0, -1
	colors: map[[4]u8]bool
	defer delete(colors)
	for id, i in scenery.canvas.ids {
		if id == 0 {continue}
		pixel := pixels[(a.y + i / a.w) * 840 + a.x + i % a.w]
		if pixel.a == 255 {opaque += 1}
		colors[pixel] = true
		visible += 1
		hit = i
	}
	for &shape in scenery.cache {
		for img in shape.textures {if len(img.pixels) > 0 {textures += 1}}
	}
	fmt.println(
		"Kavala",
		scenery.drawn,
		"objects",
		scenery.faces,
		"triangles",
		textures,
		"textures",
		visible,
		"object pixels",
		len(colors),
		"colors",
	)
	testing.expect(t, scenery.drawn > 10 && scenery.faces > 1000 && textures > 2)
	testing.expect(t, visible > 1000 && opaque > 1000 && len(colors) > 128)
	testing.expect(t, len(scenery.patch.image.pixels) > 0 && scenery.bytes <= 128 << 20)
	if hit < 0 {return}
	desk.x, desk.y = a.x + hit % a.w, a.y + hit / a.w
	id := screen_object(a)
	testing.expect(t, id == scenery.canvas.ids[hit] && int(id) <= len(scenery.data.world.objects))
	desk.x = a.x - 1
	testing.expect(t, screen_object(a) == 0)
}

check_camera_motion :: proc(t: ^testing.T, v: ^Preview, r: ^sdl.Renderer, a: Region) {
	desk.x, desk.y = a.x + a.w / 2, a.y + a.h / 2
	c := desk.camera
	p, ok := terrain_hit(a, desk.heights, c, desk.x, desk.y)
	testing.expect(t, ok && abs(p.x - c.center.x) < 0.1 && abs(p.z - c.center.y) < 0.1)
	e: sdl.Event
	e.type = .MOUSE_WHEEL
	e.wheel.y = 1
	_ = camera_event(v, &e, a)
	testing.expect(t, desk.camera.distance < c.distance && screen_object(a) == 0)
	e = {}
	e.type = .MOUSE_BUTTON_DOWN
	e.button.button = sdl.BUTTON_LEFT
	_ = camera_event(v, &e, a)
	e.type = .MOUSE_MOTION
	e.motion.xrel = 52
	e.motion.yrel = 18
	_ = camera_event(v, &e, a)
	e.type = .MOUSE_BUTTON_UP
	_ = camera_event(v, &e, a)
	testing.expect(
		t,
		desk.camera.yaw != c.yaw && desk.camera.pitch != c.pitch && !desk.camera.orbit,
	)
	previous := scenery.stamp
	perspective(v, r, a)
	testing.expect(t, sdl.RenderPresent(r) && scenery.ready && scenery.stamp > previous)
}

check_placed_model :: proc(t: ^testing.T, v: ^Preview, r: ^sdl.Renderer, a: Region) {
	// Raise the test container above rooftops to exercise its own pick ID.
	p := desk.camera.center
	height, _ := on_ground(p.x, p.y)
	append(
		&v.scene.points,
		mission.Entity {
			kind = "Object",
			object_type = "Land_Cargo20_blue_F",
			position = {p.x, height + 22, p.y},
		},
	)
	stamp := scenery.stamp
	perspective(v, r, a)
	testing.expect(t, sdl.RenderPresent(r) && scenery.stamp > stamp)
	found := false
	for id, i in scenery.canvas.ids {
		if id != Mission_Bit {continue}
		desk.x, desk.y = a.x + i % a.w, a.y + i / a.w
		found = screen_object(a) == Mission_Bit
		break
	}
	testing.expect(t, found, "No projected mission object pick ID.")
	clear(&v.scene.points)
	perspective(v, r, a)
	testing.expect(t, sdl.RenderPresent(r) && screen_object(a) & Mission_Bit == 0)
}

check_world_detail :: proc(t: ^testing.T, v: ^Preview, r: ^sdl.Renderer, a: Region) {
	original := desk.prefs
	defer desk.prefs = original
	testing.expect(t, scenery.sun.active)
	original_count := scenery.drawn
	desk.prefs.shadows = 2
	desk.prefs.haze = 2
	desk.prefs.objects = 3
	desk.prefs.texture = 2
	desk.prefs.detail = 2
	perspective(v, r, a)
	testing.expect(t, sdl.RenderPresent(r) && scenery.ready && !scenery.sun.active)
	testing.expect(t, scenery.drawn > 0 && scenery.drawn < original_count)
	largest := 0
	for &shape in scenery.cache {
		for img in shape.textures {largest = max(largest, img.width, img.height)}
	}
	fmt.println("Reduced distance", scenery.drawn, "objects, largest texture", largest)
	testing.expect(t, largest == 128)
	desk.prefs.objects = 2
	_, active := scene_begin(&scenery, a, desk.camera)
	testing.expect(t, !active && screen_object(a) == 0)
}

check_actor_models :: proc(t: ^testing.T, v: ^Preview, r: ^sdl.Renderer, a: Region) {
	original := desk.camera
	defer desk.camera = original
	desk.camera = Orbit {
		center   = {14600, 16730},
		distance = 16,
		pitch    = 0.35,
		yaw      = 0.1,
	}
	for class, i in ([2]string{"B_Soldier_SL_F", "B_MRAP_01_F"}) {
		x := 14597.0 + 5 * f64(i)
		height, _ := on_ground(x, 16730)
		append(
			&v.scene.points,
			mission.Entity {
				kind = "Object",
				object_type = class,
				position = {x, height, 16730},
				angles = {0, 2.4, 0},
			},
		)
	}
	defer clear(&v.scene.points)
	perspective(v, r, a)
	testing.expect(t, sdl.RenderPresent(r))
	visible: [2]int
	for id in scenery.canvas.ids {
		if id == Mission_Bit {visible[0] += 1}
		if id == Mission_Bit | 1 {visible[1] += 1}
	}
	fmt.println("Character and vehicle pixels", visible)
	testing.expect(t, visible[0] > 40 && visible[1] > 500)
	testing.expect(t, len(scenery.placements) == 2)
	if len(scenery.placements) != 2 {return}
	offset := len(scenery.data.world.models) * World_LODs
	body := &scenery.cache[offset + len(catalogue) + scenery.placements[0].slot]
	testing.expect(t, body.body && body.foot < -0.5 && scenery.cache[offset].bytes > 0)
}
