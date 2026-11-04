package main

A :: struct {}
B :: struct {}
S :: []u8
I :: #type int
#assert(A != B)
#assert(S == []u8)
#assert(I == int)

main :: proc() {}
