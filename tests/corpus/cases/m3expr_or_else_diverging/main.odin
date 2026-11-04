package main

value :: proc() -> (int, bool) {return 13, true}

main :: proc() {
	assert((value() or_else unreachable()) == 13)
	assert(((value()) or_else ((unreachable()))) == 13)
}