package main

E :: enum {A, B}
S :: bit_set[E]

check :: proc(s: S, x: E, p: ^S, integers: bit_set[0..=7], i: int) {
	_ = (.A) in (s)
	_ = (x) not_in (s)
	_ = (x) in (S{.A})
	_ = (x) in (p)
	_ = (i) in (integers)
}
