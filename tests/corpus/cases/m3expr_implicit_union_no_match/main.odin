package main

E :: enum {Other}
U :: union {E, int}

main :: proc() {
	value: U = .Missing
	_ = value
}
