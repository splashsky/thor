package main

E :: enum {A, B}
F :: enum {A, B}
G :: enum i8 {A, B}

check :: proc(values: map[E]int, set: bit_set[E], same: F, different: G) {
	_ = (same) in (values)
	_ = (different) not_in (set)
}
