package main
I :: struct { q: int }
O :: struct { using i: I, w: int }
N :: offset_of(O, q)
main :: proc() {
	a: [N]int
	b: [0]int
	a = b
}
