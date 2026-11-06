package main

E :: enum {A, B}
S :: (bit_set[(E); (u8)])
A :: (S{(.A)})
B :: (S{(.B)})
Bad :: ((A) * (B))
main :: proc() {}
