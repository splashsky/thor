package main
V :: (#simd ([4]u8))
v: (V) : ((u8)((7)))
a: ([4]u8) : ((u8)((3)))
b: (V) : (1)
#assert(((size_of((type_of((v))))) == (4)))
main :: proc() {
    values := transmute(([4]u8))(v)
    other := transmute(([4]u8))(b)
    assert(((values[(0)]) == (7)) && ((values[(3)]) == (7)) && ((a[(3)]) == (3)) && ((other[(1)]) == (1)))
}
