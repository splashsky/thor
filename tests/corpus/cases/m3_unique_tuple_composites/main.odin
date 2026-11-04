package main

identity :: proc(value: $T) -> T {return value}
apply :: proc(callback: $F) -> int {return callback(1)}

main :: proc() {
	blank: proc(cb: proc(_: int) -> int) -> int = apply
	unnamed: proc(cb: proc(int) -> int) -> int = apply
	first: proc(cb: proc(first: int) -> int) -> int = apply
	second: proc(cb: proc(second: int) -> int) -> int = apply
	assert(blank != nil && unnamed != nil && first != nil && second != nil)
	assert(blank == unnamed && unnamed != first && first != second)

	record_a: proc(value: struct{cb: proc(first: int) -> int}) -> struct{cb: proc(first: int) -> int} = identity
	record_b: proc(value: struct{cb: proc(second: int) -> int}) -> struct{cb: proc(second: int) -> int} = identity
	assert(record_a != nil && record_b != nil && record_a != record_b)

	pointer_a: proc(value: ^proc(first: int) -> int) -> ^proc(first: int) -> int = identity
	pointer_b: proc(value: ^proc(second: int) -> int) -> ^proc(second: int) -> int = identity
	assert(pointer_a != nil && pointer_b != nil && pointer_a != pointer_b)

	map_a: proc(value: map[int]proc(first: int) -> int) -> map[int]proc(first: int) -> int = identity
	map_b: proc(value: map[int]proc(second: int) -> int) -> map[int]proc(second: int) -> int = identity
	assert(map_a != nil && map_b != nil && map_a != map_b)
}
