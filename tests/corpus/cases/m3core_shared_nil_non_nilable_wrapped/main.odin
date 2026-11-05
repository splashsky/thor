package main
S :: struct {x: int}
Bad :: union #shared_nil {(S), (#simd[4]int)}
main :: proc() {}
