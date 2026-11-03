package main

A :: distinct proc(int) -> int
B :: distinct proc(int) -> int
N :: distinct int
U :: union {N, string}
PU :: union {A, string}

main :: proc() {
	a: A
	b: B
	a = b
	p: ^int
	mp: [^]int
	p = mp
	mp = p
	n: N
	u: U
	u = n
	pu: PU
	pu = b
	_ = a
	_ = u
	_ = pu
}
