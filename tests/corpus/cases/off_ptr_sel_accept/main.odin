package main
S :: struct { x: int }
main :: proc() {
	p: ^S
	n: uintptr = offset_of(p.x)
	_ = n
	_ = p
}
