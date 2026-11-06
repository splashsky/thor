package main

Record :: struct {field: int}

@(require_results)
get :: proc(value: ^Record) -> ^Record { return value }

check :: proc(value: ^Record) {
	_ = (get((value))).field
}
