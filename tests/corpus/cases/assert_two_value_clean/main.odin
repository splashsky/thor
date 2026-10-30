package main
U :: union{int, string}
main :: proc() {
u: U = 7
x, ok := u.(int)
_, _ = x, ok
}
