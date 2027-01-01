// SPDX-License-Identifier: MPL-2.0
package mission

import "core:strconv"
import "core:strings"

Token :: struct {
	text:  string,
	start: int,
}

letter :: proc(c: u8) -> bool {
	return 'a' <= c && c <= 'z' || 'A' <= c && c <= 'Z' || c == '_'
}

digit :: proc(c: u8) -> bool {
	return '0' <= c && c <= '9'
}

advance :: proc(p: ^Parser) {
	s := p.source
	p.token = {}
	for p.at < len(s) && p.err == .None {
		start := p.at
		c := s[start]
		p.at += 1
		switch c {
		case ' ', '\n', '\r', '\t':
			continue
		case '/':
			if p.at < len(s) && s[p.at] == '/' {
				for p.at < len(s) && s[p.at] != '\n' {p.at += 1}
				continue
			}
			if p.at < len(s) && s[p.at] == '*' {
				end := strings.index(s[p.at + 1:], "*/")
				if end >= 0 {
					p.at += end + 3
					continue
				}
			}
			p.err = .Syntax
			return
		case '"':
			for {
				if p.at == len(s) {
					p.err = .Syntax
					return
				}
				p.at += 1
				if s[p.at - 1] != '"' {continue}
				if p.at == len(s) || s[p.at] != '"' {break}
				p.at += 1 // Doubled quotes inside an SQM literal.
			}
		case '#':
			p.err = .Unsupported
			return
		case '\\':
			if p.at == len(s) || s[p.at] != 'n' {
				p.err = .Syntax
				return
			}
			p.at += 1
		case '{', '}', '[', ']', '=', ';', ',':
		case:
			if letter(c) {
				for p.at < len(s) && (letter(s[p.at]) || digit(s[p.at])) {p.at += 1}
			} else if digit(c) || c == '-' || c == '+' || c == '.' {
				for p.at < len(s) &&
				    (digit(s[p.at]) || strings.index_byte("eE+-.", s[p.at]) >= 0) {
					p.at += 1
				}
			} else {
				p.err = .Syntax
				return
			}
		}
		p.token = {s[start:p.at], start}
		return
	}
}

accept :: proc(p: ^Parser, text: string) -> bool {
	if p.token.text != text {return false}
	advance(p)
	return true
}

expect :: proc(p: ^Parser, text: string) {
	if !accept(p, text) && p.err == .None {p.err = .Syntax}
}

number :: proc(text: string) -> (f64, bool) {
	if text == "" || len(text) > 48 || letter(text[0]) {return 0, false}
	n: int
	value, ok := strconv.parse_f64(text, &n)
	return value, ok && n == len(text) && value >= -3.4e38 && value <= 3.4e38
}
