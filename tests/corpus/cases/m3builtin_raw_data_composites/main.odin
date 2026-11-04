package main

Index :: enum {A, B, C}
Element :: distinct u16

main :: proc() {
	indexed: [Index]Element
	vector: #simd[4]Element
	fixed: [dynamic; 5]Element
	multiple: [^]#simd[4]Element
	#assert(type_of(raw_data(&indexed)) == [^]Element)
	#assert(type_of(raw_data(&vector)) == [^]Element)
	#assert(type_of(raw_data(&fixed)) == [^]Element)
	#assert(type_of(raw_data(multiple)) == [^]Element)
}
