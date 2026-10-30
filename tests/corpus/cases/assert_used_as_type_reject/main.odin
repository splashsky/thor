package main
x := 5
U :: union{int, string}
main :: proc() {
u: U = 7
y := u.(x)
_, _ = u, y
}
