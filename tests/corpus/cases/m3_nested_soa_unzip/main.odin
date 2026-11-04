package main
S :: struct{x:int}
T :: #soa[]#soa[dynamic]S
main :: proc() {
	t: T
	x, length, capacity, allocator := soa_unzip(t)
	#assert(type_of(x) == [][^]int)
	#assert(type_of(length) == []int)
	#assert(type_of(capacity) == []int)
	#assert(size_of(allocator) == size_of([]int))
}
