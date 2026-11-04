package main

E :: enum u8 { A = 0, _ = 5, B, _, C }
#assert(len(E) == 3)
#assert(int(E.B) == 6)
#assert(int(E.C) == 8)

main :: proc() {}
