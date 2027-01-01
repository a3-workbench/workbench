// SPDX-License-Identifier: MPL-2.0
package audio

import le "core:encoding/endian"
import "core:math"

Clip :: struct {
	rate, channels: int,
	pcm:            []byte,
}

Edit :: struct {
	start_ms, end_ms, gain_db: int,
	mono, normalize:           bool,
}

// The returned clip borrows the input. Skip metadata and its RIFF word padding.
decode :: proc(data: []byte) -> (Clip, bool) {
	if len(data) < 12 ||
	   string(data[:4]) != "RIFF" ||
	   string(data[8:12]) != "WAVE" ||
	   int(le.unchecked_get_u32le(data[4:])) != len(data) - 8 {return {}, false}
	c: Clip
	for offset := 12; offset < len(data); {
		if len(data) - offset < 8 {return {}, false}
		tag := string(data[offset:offset + 4])
		size := int(le.unchecked_get_u32le(data[offset + 4:]))
		offset += 8
		if size + size % 2 > len(data) - offset {return {}, false}
		chunk := data[offset:offset + size]
		switch tag {
		case "fmt ":
			if size < 16 ||
			   c.rate != 0 ||
			   le.unchecked_get_u16le(chunk) != 1 ||
			   le.unchecked_get_u16le(chunk[14:]) != 16 {return {}, false}
			c.channels = int(le.unchecked_get_u16le(chunk[2:]))
			c.rate = int(le.unchecked_get_u32le(chunk[4:]))
			if c.channels < 1 ||
			   c.channels > 2 ||
			   c.rate < 1 ||
			   c.rate > 384000 ||
			   int(le.unchecked_get_u16le(chunk[12:])) != 2 * c.channels ||
			   int(le.unchecked_get_u32le(chunk[8:])) != 2 * c.channels * c.rate {return {}, false}
		case "data":
			if c.rate == 0 || len(c.pcm) != 0 || size == 0 || size % (2 * c.channels) != 0 {
				return {}, false
			}
			c.pcm = chunk
		}
		offset += size + size % 2
	}
	return c, len(c.pcm) > 0
}

header :: proc(rate, channels, size: int) -> []byte {
	data := make([]byte, 44 + size)
	copy(data, transmute([]byte)string("RIFF"))
	le.put_u32(data[4:], .Little, u32(36 + size))
	copy(data[8:], transmute([]byte)string("WAVEfmt "))
	le.put_u32(data[16:], .Little, 16)
	le.put_u16(data[20:], .Little, 1)
	le.put_u16(data[22:], .Little, u16(channels))
	le.put_u32(data[24:], .Little, u32(rate))
	le.put_u32(data[28:], .Little, u32(rate * channels * 2))
	le.put_u16(data[32:], .Little, u16(channels * 2))
	le.put_u16(data[34:], .Little, 16)
	copy(data[36:], transmute([]byte)string("data"))
	le.put_u32(data[40:], .Little, u32(size))
	return data
}

sample :: proc(bytes: []byte, mix: bool) -> int {
	left := int(i16(le.unchecked_get_u16le(bytes)))
	if !mix {return left}
	right := int(i16(le.unchecked_get_u16le(bytes[2:])))
	return (left + right) / 2
}

// Cut on frame boundaries, downmix before measuring peak, preserve stereo balance.
render :: proc(data: []byte, edit: Edit) -> ([]byte, bool) {
	c, ok := decode(data)
	if !ok ||
	   edit.start_ms < 0 ||
	   edit.start_ms > 0xffff_ffff ||
	   edit.end_ms < 0 ||
	   edit.end_ms > 0xffff_ffff ||
	   edit.gain_db < -96 ||
	   edit.gain_db > 24 {return nil, false}
	frames := len(c.pcm) / (2 * c.channels)
	start := edit.start_ms * c.rate / 1000
	stop := edit.end_ms * c.rate / 1000 if edit.end_ms != 0 else frames
	if start >= stop || stop > frames {return nil, false}
	mix := c.channels == 2 && edit.mono
	channels := 1 if mix else c.channels
	stride := 4 if mix else 2
	src := c.pcm[start * 2 * c.channels:stop * 2 * c.channels]
	scale := math.pow(10.0, f64(edit.gain_db) / 20.0)
	if edit.normalize {
		peak := 0
		for i := 0; i < len(src); i += stride {peak = max(peak, abs(sample(src[i:], mix)))}
		if peak > 0 {scale *= 32767 / f64(peak)}
	}
	out := header(c.rate, channels, 2 * channels * (stop - start))
	for i := 0; i < len(src); i += stride {
		value := math.round(f64(sample(src[i:], mix)) * scale)
		le.put_i16(out[44 + 2 * (i / stride):], .Little, i16(clamp(value, -32768, 32767)))
	}
	return out, true
}
