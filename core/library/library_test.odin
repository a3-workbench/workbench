// SPDX-License-Identifier: MPL-2.0
package library

import "core:fmt"
import "core:os"
import "core:testing"

fixture :: proc(path, prefix, name, payload: string, compressed := false) -> bool {
	data: [512]byte
	copy(data[:], transmute([]byte)string("\x00sreV"))
	cursor := 21
	for field in ([2]string{"prefix", prefix}) {
		cursor += copy(data[cursor:], transmute([]byte)field) + 1
	}
	cursor += 1
	cursor += copy(data[cursor:], transmute([]byte)name) + 1
	if compressed {copy(data[cursor:], transmute([]byte)string("srpC"))}
	data[cursor + 16] = byte(len(payload))
	cursor += 41
	cursor += copy(data[cursor:], transmute([]byte)payload)
	return os.write_entire_file(path, data[:cursor]) == nil
}

@(test)
nested_archive_and_normalization :: proc(t: ^testing.T) {
	dir, err := os.make_directory_temp("", "a3wb-mount-", context.temp_allocator)
	testing.expect(t, err == nil)
	if err != nil {return}
	defer os.remove_all(dir)
	testing.expect(
		t,
		fixture(fmt.tprintf("%s/top.pbo", dir), "A3\\houses", "small\\hut.p3d", "top!"),
	)
	testing.expect(
		t,
		fixture(fmt.tprintf("%s/homes.PBO", dir), "a3/houses/small", "HUT.p3d", "nest"),
	)
	idx := open(dir)
	defer destroy(&idx)
	testing.expect(t, len(idx.archives) == 2 && len(idx.models) == 0)
	_, _ = read_model(&idx, "a3/houses/missing.p3d")
	first, ok := read_model(&idx, "\\A3\\Houses\\Small\\hut.P3D")
	defer delete(first)
	testing.expect(t, ok && string(first) == "nest" && len(idx.models) == 1)
	second, found := read_model(&idx, "a3/houses/small/hut.p3d")
	defer delete(second)
	testing.expect(t, found && string(second) == "nest" && raw_data(first) != raw_data(second))
}

@(test)
reject_bad_paths_and_compressed_models :: proc(t: ^testing.T) {
	dir, err := os.make_directory_temp("", "a3wb-mount-", context.temp_allocator)
	testing.expect(t, err == nil)
	if err != nil {return}
	defer os.remove_all(dir)
	testing.expect(
		t,
		fixture(fmt.tprintf("%s/house.pbo", dir), "a3/houses", "a.p3d", "fake", true),
	)
	idx := open(dir)
	defer destroy(&idx)
	for name in ([]string{"a3/houses/../a.p3d", "//a3/houses/a.p3d", "a3//houses/a.p3d", "a3/houses/a.paa", "c:/a3/houses/a.p3d", "a3/houses/a.p3d\x00"}) {
		data, ok := read_model(&idx, name)
		delete(data)
		testing.expect(t, !ok)
	}
	testing.expect(t, len(idx.archives) == 1 && !idx.archives[0].loaded)
	data, ok := read_model(&idx, "a3/houses/a.p3d")
	delete(data)
	testing.expect(t, !ok && idx.archives[0].loaded)
}

@(test)
local_terrain_mounts :: proc(t: ^testing.T) {
	dir, err := os.make_directory_temp("", "a3wb-world-", context.temp_allocator)
	if err != nil {testing.expect(t, false); return}
	defer os.remove_all(dir)
	world := fmt.tprintf("%s/main.PBO", dir)
	testing.expect(t, fixture(world, "Demo\\island", "world.wrp", "OPRW"))
	testing.expect(
		t,
		fixture(fmt.tprintf("%s/models.pbo", dir), "Demo\\buildings", "hut.p3d", "test"),
	)
	dxt1 := []byte{1, 255, 0, 0, 4, 0, 4, 0, 8, 0, 0, 0, 248, 0, 0, 0, 0, 0, 0}
	testing.expect(
		t,
		fixture(fmt.tprintf("%s/textures.pbo", dir), "Demo/textures", "red.paa", string(dxt1)),
	)
	testing.expect(t, fixture(fmt.tprintf("%s/unsafe.pbo", dir), "../bad", "file.p3d", "test"))
	idx := open(dir)
	defer destroy(&idx)
	testing.expect(t, len(idx.archives) == 0)
	mount_world(&idx, fmt.tprintf("%s/missing.pbo", dir))
	testing.expect(t, len(idx.archives) == 0)
	mount_world(&idx, world)
	mount_world(&idx, world)
	testing.expect(t, len(idx.archives) == 3)
	for name in ([]string{"demo/../bad/file.p3d", "C:/demo/buildings/hut.p3d", "demo//buildings/hut.p3d", "demo/buildings/../../file.p3d", "demo/buildings/hut.p3d\x00"}) {
		data, ok := read_model(&idx, name)
		delete(data)
		testing.expect(t, !ok)
	}
	for a in idx.archives {testing.expect(t, !a.loaded)}
	data, ok := read_model(&idx, "\\DEMO\\Buildings\\Hut.P3D")
	defer delete(data)
	testing.expect(t, ok && string(data) == "test")
	img, loaded := read_texture(&idx, "demo/textures/red.paa", 128)
	defer delete(img.pixels)
	testing.expect(t, loaded && img.width == 4 && img.pixels[0] == 255)
}

@(test)
independent_worker_directories :: proc(t: ^testing.T) {
	dir, err := os.make_directory_temp("", "a3wb-reader-", context.temp_allocator)
	if err != nil {testing.expect(t, false); return}
	defer os.remove_all(dir)
	testing.expect(t, fixture(fmt.tprintf("%s/tree.pbo", dir), "a3/trees", "pine.p3d", "pine"))
	idx := open(dir)
	defer destroy(&idx)
	worker := fork_reader(&idx)
	bytes, ok := read_model(&worker, "a3/trees/pine.p3d")
	defer delete(bytes)
	testing.expect(t, ok && string(bytes) == "pine" && len(idx.models) == 0)
	destroy_reader(&worker)
	other, found := read_model(&idx, "a3/trees/pine.p3d")
	defer delete(other)
	testing.expect(t, found && string(other) == "pine")
}
