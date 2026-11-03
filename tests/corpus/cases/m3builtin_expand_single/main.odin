package main

Array :: distinct [1]i32
Record :: struct {field: u8}
E :: expand_values

unpack :: proc(x: Array) -> i32 {
	return E(x)
}

unpack_record :: proc(x: Record) -> u8 {
	return E(x)
}

main :: proc() {}
