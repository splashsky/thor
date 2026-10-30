package main
M :: distinct matrix[2, 2]f32
N :: distinct matrix[2, 2]f32
main :: proc() {
a: M
c: N
x := a + c
y := a + 1
_, _ = x, y
}
