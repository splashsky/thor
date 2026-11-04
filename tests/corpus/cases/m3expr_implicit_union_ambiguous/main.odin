package main

E :: enum {Missing}
F :: enum {Missing}
V :: union {E, F}

main :: proc() {
	value: V = (.Missing)
	_ = value
}
