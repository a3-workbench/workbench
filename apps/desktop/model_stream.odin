// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/library"
import "../../core/mission"
import "base:runtime"
import "core:strings"
import "core:thread"

// The render thread collects visible misses in placement and distance order.
// A busy batch never grows. Camera changes replace the waiting list naturally
// on the first frame after completion.
Model_Request :: struct {
	slot:    int,
	stance:  mission.Stance,
	compact: bool,
	path:    string,
	shape:   Shape,
}

Model_Stream :: struct {
	worker:                                 ^thread.Thread,
	storage:                                runtime.Allocator,
	reader:                                 library.Index,
	opened:                                 bool,
	texture, world_slots, count, completed: int,
	jobs:                                   [32]Model_Request,
	images:                                 map[string]Surface_Image,
}

stop_streams :: proc(s: ^Scenery) {
	stop_models(&s.models)
	gpu_stop_patch(s)
	gpu_stop_cover(s)
}

request_model :: proc(
	s: ^Scenery,
	slot: int,
	path: string,
	compact := false,
	stance: mission.Stance = .Auto,
) {
	q := &s.models
	s.gpu.pending = true
	s.cache[slot].deferred = s.stamp
	if q.worker != nil || q.count == len(q.jobs) {return}
	q.jobs[q.count] = {
		slot    = slot,
		stance  = stance,
		compact = compact,
		path    = strings.clone(path),
	}
	q.count += 1
}

start_models :: proc(s: ^Scenery) {
	q := &s.models
	if q.worker != nil || q.count == 0 {return}
	if !q.opened {
		q.reader = library.fork_reader(&s.data.archive)
		q.opened = true
	}
	q.storage = context.allocator
	q.world_slots = len(s.data.world.models) * World_LODs
	q.texture = desk.prefs.texture
	q.worker = thread.create_and_start_with_poly_data(q, read_models)
}

// Only the worker touches the private archive reader and the batch images.
// Limit the work published together so a dense street cannot upload its
// entire texture set in one frame.
read_models :: proc(q: ^Model_Stream) {
	context.allocator = q.storage
	scratch: Scenery
	scratch.data.archive = q.reader
	bytes := 0
	for &job in q.jobs[:q.count] {
		q.completed += 1
		if decode_shape(
			&scratch,
			&job.shape,
			job.slot,
			job.path,
			q.world_slots,
			q.texture,
			job.compact,
			job.stance,
		) {
			bytes += job.shape.bytes
			if bytes + scratch.bytes >= 4 << 20 {break}
		}
		free_all(context.temp_allocator)
	}
	q.reader = scratch.data.archive
	q.images = scratch.images
}

stop_models :: proc(q: ^Model_Stream) {
	if q.worker != nil {
		thread.join(q.worker)
		thread.destroy(q.worker)
	}
	scratch := Scenery {
		images = q.images,
	}
	for &job in q.jobs[:q.count] {
		free_shape(&scratch, &job.shape)
		delete(job.path)
	}
	delete(scratch.images)
	library.destroy_reader(&q.reader)
	q^ = {}
}

// Merge shared textures on the owner thread. The cache owns one pixel
// allocation per path even when different batches decode the same image.
adopt_images :: proc(s: ^Scenery, q: ^Model_Stream) {
	for key, item in q.images {
		if old, found := s.images[key]; found {
			old.refs += item.refs
			s.images[old.key] = old
			delete(item.image.pixels)
		} else {
			s.images[item.key] = item
			s.bytes += len(item.image.pixels)
		}
	}
	for &job in q.jobs[:q.completed] {
		for &image, i in job.shape.textures {
			if len(image.pixels) > 0 {image = s.images[job.shape.materials.paths[i]].image}
		}
	}
	for key, item in q.images {if raw_data(s.images[key].key) != raw_data(item.key) {delete(item.key)}}
	delete(q.images)
	q.images = nil
}

finish_models :: proc(s: ^Scenery) {
	q := &s.models
	if q.worker == nil {return}
	if !thread.is_done(q.worker) {s.gpu.pending = true; return}
	thread.join(q.worker)
	thread.destroy(q.worker)
	q.worker = nil
	adopt_images(s, q)
	for &job, i in q.jobs[:q.count] {
		delete(job.path)
		if i >= q.completed {continue}
		target := &s.cache[job.slot]
		if target.attempted || !evict_shapes(s, job.shape.bytes, true) {
			free_shape(s, &job.shape)
			target.deferred, target.denied = s.stamp, s.stamp
			continue
		}
		target^ = job.shape
		target.last = s.stamp
		s.bytes += target.bytes
	}
	q.completed, q.count = 0, 0
}
