package main

main :: proc() {
	value: union {int, string} = (.Missing)
	_ = value
}
