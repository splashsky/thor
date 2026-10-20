package main

main :: proc() {
	p := foo()
	_ = p
	foo :: proc() -> int {
		return 7
	}
}
