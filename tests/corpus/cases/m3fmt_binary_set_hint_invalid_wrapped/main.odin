package main

E :: enum {A, B}
S :: (bit_set[(E); (u8)])
Base :: (S{(.A)})
Bad :: ((Base) + ({(.Missing)}))
main :: proc() {}
