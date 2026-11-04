package main

A :: 9
E :: enum {A, _, B = A + 1}

#assert(int(E.B) == 1)

main :: proc() {
	value: E = .B
	_ = value == E.B
}
