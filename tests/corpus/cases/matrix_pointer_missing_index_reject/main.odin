package main
f :: proc(m: ^matrix[2,2]f32) { _ = m[0, missing] }
main :: proc() {}
