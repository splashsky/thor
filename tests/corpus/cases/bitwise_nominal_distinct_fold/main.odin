package main
A :: distinct int
main :: proc() {
x: A: 7
b :: x & 1.0
#assert(b == 1)
}
