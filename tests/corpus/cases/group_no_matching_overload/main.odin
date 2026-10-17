package main

mix_a :: proc(a: i32, b: i64) {}
mix_b :: proc(a: i64, b: i32) {}
mix :: proc{mix_a, mix_b}

main :: proc() {
	mix("x", "y")
}
