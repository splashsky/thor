package main
E :: enum {A, B, C}
main :: proc() {
x: bit_set[E] = 1
_ = x
}
