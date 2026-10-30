package main
main :: proc() {
x: [3]f32 = {1, 2, 3}
y := x & [3]f32{1, 2, 3}
_ = y
}
