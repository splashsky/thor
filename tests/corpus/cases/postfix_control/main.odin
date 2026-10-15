package main

import "core:fmt"

Record :: struct {value: int}

maybe :: proc(ok: bool) -> (Record, bool) {
	return {42}, ok
}

read :: proc(ok: bool) -> (value: int, found: bool) {
	return (maybe(ok) or_return).value, true
}

main :: proc() {
	record := Record{7}
	pointer := &record
	variant: union {int} = 9
	fmt.println(pointer^.value, variant.?)
	a, ok := read(true)
	b, absent := read(false)
	fmt.println(a, ok, b, absent)
	for i in 0..<3 {
		_ = maybe(i != 1) or_break
		fmt.println("break", i)
	}
	for i in 0..<3 {
		_ = maybe(i != 1) or_continue
		fmt.println("continue", i)
	}
}
