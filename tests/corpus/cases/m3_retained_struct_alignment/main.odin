package main

#assert(struct #align(4) {a: u32, b: u8} == struct {a: u32, b: u8})
#assert(struct #align(1) {a: u32, b: u8} != struct {a: u32, b: u8})
#assert(size_of(struct #align(1) {a: u32, b: u8}) == 5)
#assert(size_of(struct #align(8) {a: u32, b: u8}) == 8)
#assert(align_of(struct #raw_union #align(2) {a: u32, b: u8}) == 2)
#assert(offset_of(struct #align(1) {a: u8, b: u32}, b) == 4)

main :: proc() {}
