package main
U :: union{int}
main :: proc() {
u: U = 1
x, ok := u.(string)
_, _ = x, ok
}
