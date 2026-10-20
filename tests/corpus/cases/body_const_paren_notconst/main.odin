package main

foo :: proc(s: int) {
	C :: (s + 1)
	_ = C
}

main :: proc() {
	foo(1)
}
