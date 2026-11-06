package main

E :: enum {A, B, C}
S :: (bit_set[(E); (u8)])
Base :: (S{(.A), (.C)})
With :: ((Base) + ({(.B)}))
Without :: ((Base) - ({(.C)}))
#assert((u8(With)) == 7 && (u8(Without)) == 1)
add :: proc(x: (S)) -> (S) { return ((x) + ({(.B)})) }
main :: proc() {}
