package main

Record :: struct {number: int, truth: bool}

unpack_array :: proc(a: [2]int) -> (int, int) {
	return expand_values(a)
}

unpack_record :: proc(r: Record) -> (int, bool) {
	return expand_values(r)
}

main :: proc() {}
