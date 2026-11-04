package main

E1 :: enum {A}
E2 :: enum {A}
E3 :: enum {A, B}
Inner :: union {E1, E2}
Outer :: union {Inner, E3}

main :: proc() {
	a: Outer = .A
	b: Outer = ((.B))
	assert(a.(E3) == E3.A)
	assert(b.(E3) == E3.B)
}