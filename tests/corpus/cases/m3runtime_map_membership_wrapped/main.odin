package main

E :: enum {A, B}

check :: proc(values: map[int]string, pointer: ^map[int]string, key: int, enums: map[E]int) {
	_ = (key) in (values)
	_ = (4) not_in (values)
	_ = (key) in (pointer)
	_ = (.A) in (enums)
}
