package main

R :: (struct { flags: (bit_set[(0)..=(7)]) })
f :: (proc(x: ^(R), a: (string)) {})
g :: (proc(x: ^(R), b: (int)) {})
G :: (proc{f, g})
main :: proc() {}
