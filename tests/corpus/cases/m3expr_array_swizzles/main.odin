package main

Pair :: distinct [2]int

main :: proc() {
	value: Pair
	pointer: ^Pair
	#assert(type_of(value.xy) == Pair)
	#assert(type_of(value.yxx) == [3]int)
	#assert(type_of(pointer.xy) == Pair)
	value.xy = {1, 2}
	large: [5]int
	_ = large.xy
	larger: [32768]int
	_ = larger.xy
}
