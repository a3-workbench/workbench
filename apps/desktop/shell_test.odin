// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/texture"
import "core:os"
import "core:strings"
import "core:testing"
import "core:thread"
import sdl "vendor:sdl3"

@(test)
numbered_captures :: proc(t: ^testing.T) {
	root, err := os.make_directory_temp("", "capture-", context.temp_allocator)
	testing.expect(t, err == nil)
	if err != nil {return}
	defer os.remove_all(root)
	surface := sdl.CreateSurface(22, 17, .RGBA32)
	testing.expect(t, surface != nil)
	if surface == nil {return}
	defer sdl.DestroySurface(surface)
	r := sdl.CreateSoftwareRenderer(surface)
	testing.expect(t, r != nil)
	if r == nil {return}
	defer sdl.DestroyRenderer(r)
	sdl.SetRenderDrawColor(r, 42, 7, 185, 255)
	sdl.RenderClear(r)
	first := capture_frame(r, root)
	sdl.SetRenderDrawColor(r, 1, 2, 3, 255)
	sdl.RenderClear(r)
	second := capture_frame(r, root)
	testing.expect(
		t,
		strings.has_suffix(first, "0001.png") && strings.has_suffix(second, "0002.png"),
	)
	img, msg := texture.load(first)
	defer delete(img.pixels)
	testing.expect(t, msg == "" && img.width == 22 && img.height == 17)
	if len(img.pixels) > 0 {testing.expect(t, img.pixels[0] == 42)}
}

@(test)
installed_class_filter :: proc(t: ^testing.T) {
	root := os.get_env("A3WB_TEST_ALTIS", context.temp_allocator)
	if root == "" {return}
	defer destroy_browser()
	browser.classes = true
	browser.scan.root = strings.clone(root)
	browser.scan.storage = context.allocator
	browser.worker = thread.create_and_start_with_poly_data(&browser.scan, scan_classes)
	finish_classes()
	browser.n = copy(browser.query[:], transmute([]u8)string("cfgvehicles b_soldier_sl_f"))
	filter_browser()
	testing.expect(t, len(browser.results) > 0)
	for i in browser.results {testing.expect(t, browser_row(i).kind == "CfgVehicles")}
}

@(test)
project_files :: proc(t: ^testing.T) {
	root, err := os.make_directory_temp("", "files-", context.temp_allocator)
	testing.expect(t, err == nil)
	if err != nil {return}
	defer os.remove_all(root)
	defer destroy_browser()
	for name in ([]string{"mission.sqm", "test.FBX", "test.paa"}) {
		path, _ := os.join_path({root, name}, context.temp_allocator)
		testing.expect(t, os.write_entire_file(path, "sample") == nil)
	}
	browse_directory(root)
	testing.expect_value(t, len(browser.results), 3)
	browser.n = copy(browser.query[:], transmute([]u8)string("model test"))
	filter_browser()
	testing.expect_value(t, len(browser.results), 1)
	if len(browser.results) >
	   0 {testing.expect_value(t, browser_row(browser.results[0]).name, "test.FBX")}
}
