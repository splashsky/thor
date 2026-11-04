package p

E :: enum { A, B }
S :: struct { e: E, n: int }

f :: proc(n: int, e: E) {
	a: S = {.A, n}
	b: S = {e = .B, n = n}
	c: [2]E = {.A, e}
	d: []E = {e, .B}
	_, _, _, _ = a, b, c, d
}
