package main

foo :: proc(s: string) {
	C :: s + "x"
	_ = C
}

main :: proc() {
	foo("a")
}
