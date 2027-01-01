// SPDX-License-Identifier: MPL-2.0
package audio

import le "core:encoding/endian"
import "core:fmt"
import "core:os"
import "core:testing"

@(test)
trim_downmix_normalize :: proc(t: ^testing.T) {
	data := header(1000, 2, 16)
	defer delete(data)
	for x, i in ([8]i16{32000, 32000, 1000, -1000, -2000, -1000, 15000, 15000}) {
		le.put_i16(data[44 + i * 2:], .Little, x)
	}
	out, ok := render(data, {start_ms = 1, end_ms = 3, mono = true, normalize = true})
	defer delete(out)
	clip, valid := decode(out)
	testing.expect(t, ok && valid && clip.channels == 1 && clip.rate == 1000 && len(clip.pcm) == 4)
	if !valid || len(clip.pcm) != 4 {return}
	testing.expect(t, sample(clip.pcm, false) == 0)
	testing.expect(t, sample(clip.pcm[2:], false) == -32767)
}

@(test)
gain_saturates :: proc(t: ^testing.T) {
	data := header(44100, 2, 6 * 2)
	defer delete(data)
	for x, i in ([6]i16{32767, -32768, 0, 0, 100, -100}) {
		le.put_i16(data[44 + i * 2:], .Little, x)
	}
	out, ok := render(data, {gain_db = 6})
	defer delete(out)
	testing.expect(t, ok)
	if ok {
		for x, i in ([6]int{32767, -32768, 0, 0, 200, -200}) {
			testing.expect(t, sample(out[44 + i * 2:], false) == x)
		}
	}
}

@(test)
malformed_input :: proc(t: ^testing.T) {
	data := header(48000, 1, 8)
	defer delete(data)
	for n in 0 ..< len(data) {
		if n >= 12 {le.put_u32(data[4:], .Little, u32(n - 8))}
		_, ok := decode(data[:n])
		testing.expect(t, !ok)
	}
	le.put_u32(data[4:], .Little, u32(len(data) - 8))
	for edit in ([4]Edit{{start_ms = 2}, {end_ms = 1000}, {gain_db = 25}, {start_ms = -1}}) {
		out, ok := render(data, edit)
		delete(out)
		testing.expect(t, !ok)
	}
	le.put_u32(data[40:], .Little, 0xffffffff)
	_, valid := decode(data)
	testing.expect(t, !valid)
}

@(test)
exclusive_export :: proc(t: ^testing.T) {
	data := header(48000, 1, 8)
	defer delete(data)
	tmp, err := os.make_directory_temp("", "a3wb-test-", context.temp_allocator)
	if err != nil {testing.expect(t, false); return}
	defer os.remove_all(tmp)
	src := fmt.tprintf("%s/source.wav", tmp)
	dst := fmt.tprintf("%s/dst.WAV", tmp)
	testing.expect(t, write_new(src, data) == "")
	testing.expect(t, convert(src, dst, {normalize = true}) == "")
	testing.expect(t, convert(src, dst, {}) != "")
	testing.expect(t, convert(src, src, {}) != "")
}
