package main
U :: union{int, string}
main :: proc() {
u: U = 7
v: any
v = 1
x := u.(int)
y := v.(f32)
_, _ = x, y
}
