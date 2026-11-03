package main

A :: [2]u8
B :: [4 / 2]u8
C :: [2.0]u8
D :: [0]u8

#assert(A == B)
#assert(A == C)
#assert(size_of(A) == 2)
#assert(size_of(D) == 0)

main :: proc() {}
