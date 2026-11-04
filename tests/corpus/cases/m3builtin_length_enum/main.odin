package main

E :: enum i8 {A = -3, _ = 0, B = 4, C = 4}
Huge :: enum u64 {Low = 0, High = 18446744073709551615}
#assert(len(E) == 3)
#assert(cap(E) == 8)
#assert(cap(Huge) == 18446744073709551616)

main :: proc() {}
