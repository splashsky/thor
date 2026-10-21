package main
S :: struct { a: u8, b: int }
N :: offset_of(S, b)
main :: proc() {
	a: [N]int
	b: [8]int
	a = b
}
