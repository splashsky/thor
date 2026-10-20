package main

foo :: proc(x: zzz) {
	y := qqq
	_, _ = x, y
}

main :: proc() {
	foo(1)
}
