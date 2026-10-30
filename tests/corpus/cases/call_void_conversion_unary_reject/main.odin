package main

v :: proc(x: string) {
	_ = x
}

main :: proc() {
	y := -v(1)
	_ = y
}
