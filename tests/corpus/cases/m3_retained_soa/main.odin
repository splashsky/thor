package main

S :: struct {x: u8, y: u32}
A :: #soa[3]S
B :: #soa[3][2]u16
L :: #soa[]S
#assert(A == #soa[3]S)
#assert(A == #soa #soa[3]S)
#assert(A != struct {x: [3]u8, y: [3]u32})
#assert(size_of(A) == 16 && align_of(A) == 4)
#assert(size_of(B) == 12 && align_of(B) == 2)
#assert(size_of(L) == 24 && align_of(L) == 8)

main :: proc() {a: L = nil; _ = a}
