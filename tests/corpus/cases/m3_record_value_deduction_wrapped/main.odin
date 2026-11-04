package main

Box :: struct(N: int) {x: [N]int}
f :: (proc(x: ($T/(Box)(($N)))) {#assert((N) == (3)); _ = (x)})
main :: proc() {a: (Box)((3)); (f)((a))}
