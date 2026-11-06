package main

E :: enum {A, B}

check :: proc(values: map[E]int, set: bit_set[E], key: int) {
	_ = (key) in (values)
	_ = (key) not_in (set)
}
