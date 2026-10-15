package main

import "core:fmt"

Record :: struct {
	value: int,
	method: proc(^Record, int) -> int,
}

apply :: proc(record: ^Record, value: int) -> int {
	return record.value + value
}

main :: proc() {
	record := Record{value = 5, method = apply}
	fmt.println(record->method(7))
}
