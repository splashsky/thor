package main

#assert(size_of(union #align(1) {u64, u8}) == 9)
#assert(align_of(union #align(1) {u64, u8}) == 1)
#assert(size_of(union #no_nil #align(16) {u64, u8}) == 16)
#assert(align_of(union #no_nil #align(16) {u64, u8}) == 16)
#assert(size_of(union #align(16) {^u8}) == 16)

check_identity :: proc(a: union {u64, u8}) {
	b: union #align(8) {u64, u8} = a
	_ = b
}

main :: proc() {}
