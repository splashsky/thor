package p

S :: struct { x: int }
f :: proc(s: ^S, p: ^int) {
	s.x = p^
	p^ = s.x
}
