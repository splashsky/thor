package main
E :: enum { A, B, C }
main :: proc() {
x := #partial [E]int{.A = 1}
_ = x
}
