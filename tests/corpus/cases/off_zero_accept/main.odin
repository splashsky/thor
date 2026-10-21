package main
S :: struct { a: u8, b: int }
Z :: offset_of(S, a)
main :: proc() {
	a: [Z]int
	b: [0]int
	a = b
}
