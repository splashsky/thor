package main

L :: len
C :: cap
Bytes :: [3]u8
Empty :: [0]u64

#assert(L("aλ\x00") == 4)
#assert(L(Bytes) == 3)
#assert(C(Bytes) == 3)
#assert(L(Empty) == 0)
#assert(size_of(Empty) == 0)
#assert(size_of(u32) == 4)
#assert(align_of(u64) == 8)
#assert(size_of(3) == size_of(int))

main :: proc() {}
