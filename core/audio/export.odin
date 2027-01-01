// SPDX-License-Identifier: MPL-2.0
package audio

import "../input"
import "../toolchain"
import "core:os"
import "core:strings"

find_ffmpeg :: proc() -> string {
	override := os.get_env("A3WB_FFMPEG", context.temp_allocator)
	if override != "" {
		if os.is_absolute_path(override) && os.is_file(override) {return override}
		return ""
	}
	env := os.get_env("PATH", context.temp_allocator)
	dirs, err := os.split_path_list(env, context.temp_allocator)
	if err != nil {return ""}
	name := "ffmpeg.exe" when ODIN_OS == .Windows else "ffmpeg"
	for dir in dirs {
		if !os.is_absolute_path(dir) {continue}
		path, join_err := os.join_path({dir, name}, context.temp_allocator)
		if join_err == nil && os.is_file(path) {return path}
	}
	return ""
}

write_new :: proc(path: string, data: []byte) -> string {
	file, err := os.open(path, {.Write, .Create, .Excl})
	if err != nil {return "choose a new output path"}
	n, write_err := os.write(file, data)
	close_err := os.close(file)
	if write_err != nil || close_err != nil || n != len(data) {
		_ = os.remove(path)
		return "cannot write audio"
	}
	return ""
}

convert :: proc(src, dst: string, edit: Edit) -> string {
	if os.exists(dst) {return "choose a new output path"}
	ogg := strings.has_suffix(strings.to_lower(dst, context.temp_allocator), ".ogg")
	if !ogg && !strings.has_suffix(strings.to_lower(dst, context.temp_allocator), ".wav") {
		return "choose a WAV or Ogg output"
	}
	data, ok := input.read(src, 256 << 20)
	if !ok {return "cannot read audio (256 MiB limit)"}
	defer delete(data)
	wav, valid := render(data, edit)
	if !valid {return "expected PCM16 mono or stereo WAV and valid edit range"}
	defer delete(wav)
	if !ogg {return write_new(dst, wav)}
	ffmpeg := find_ffmpeg()
	if ffmpeg == "" {return "install FFmpeg on PATH or set A3WB_FFMPEG to its absolute path"}
	tmp, err := os.make_directory_temp("", "a3wb-audio-", context.temp_allocator)
	if err != nil {return "cannot create temporary folder"}
	defer os.remove_all(tmp)
	// Only give the encoder a regenerated PCM stream and fixed filenames.
	if msg := write_new(strings.concatenate({tmp, "/in.wav"}, context.temp_allocator), wav);
	   msg != "" {return msg}
	status, _ := toolchain.run_child(
		{
			ffmpeg,
			"-nostdin",
			"-loglevel",
			"error",
			"-n",
			"-f",
			"wav",
			"-i",
			"in.wav",
			"-c:a",
			"libvorbis",
			"-q:a",
			"5",
			"out.ogg",
		},
		tmp,
		"ffmpeg",
	)
	if status != 0 {return "FFmpeg Vorbis encoding failed"}
	encoded, read := input.read(
		strings.concatenate({tmp, "/out.ogg"}, context.temp_allocator),
		256 << 20,
	)
	defer delete(encoded)
	if !read ||
	   len(encoded) < 4 ||
	   string(encoded[:4]) != "OggS" {return "cannot read encoded Ogg"}
	return write_new(dst, encoded)
}
