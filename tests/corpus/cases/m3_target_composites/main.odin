package main

main :: proc() {
	#assert(size_of(rawptr) == 8);       #assert(align_of(rawptr) == 8)
	#assert(size_of(cstring) == 8);      #assert(align_of(cstring) == 8)
	#assert(size_of(cstring16) == 8);    #assert(align_of(cstring16) == 8)
	#assert(size_of(string) == 16);      #assert(align_of(string) == 8)
	#assert(size_of(string16) == 16);    #assert(align_of(string16) == 8)
	#assert(size_of(any) == 16);         #assert(align_of(any) == 8)
	#assert(size_of(typeid) == 8);       #assert(align_of(typeid) == 8)
	#assert(size_of(^int) == 8);         #assert(align_of(^int) == 8)
	#assert(size_of([^]int) == 8);       #assert(align_of([^]int) == 8)
	#assert(size_of([]int) == 16);       #assert(align_of([]int) == 8)
	#assert(size_of([dynamic]int) == 40); #assert(align_of([dynamic]int) == 8)
	#assert(size_of(map[int]int) == 32); #assert(align_of(map[int]int) == 8)
	#assert(size_of(proc()) == 8);        #assert(align_of(proc()) == 8)
}
