package main

Record :: struct {value: int}
Named_Array :: distinct [3]u8

main :: proc() {
	record: Record
	array: Named_Array
	slice: []u8
	pointer: ^int
	#assert(type_of(record) == Record)
	#assert(type_of(array) == Named_Array)
	#assert(type_of(slice) == []u8)
	#assert(type_of(pointer) == ^int)
}
