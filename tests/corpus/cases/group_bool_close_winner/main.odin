package main

mix_a :: proc(a: i32) {}
mix_b :: proc(a: string) {}
mix :: proc{mix_a, mix_b}

main :: proc() {
	mix(true)
}
