package main

foo :: proc(s: string) {
	C :: "x" + s
	_ = C
}

main :: proc() {
	foo("a")
}
