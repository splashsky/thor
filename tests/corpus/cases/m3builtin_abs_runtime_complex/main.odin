package main

Complex :: distinct complex64
Quaternion :: distinct quaternion256

small_complex :: proc(x: Complex) -> f32 { return abs(x) }
large_complex :: proc(x: complex128) -> f64 { return abs(x) }
small_quaternion :: proc(x: quaternion128) -> f32 { return abs(x) }
large_quaternion :: proc(x: Quaternion) -> f64 { return abs(x) }

main :: proc() {}
