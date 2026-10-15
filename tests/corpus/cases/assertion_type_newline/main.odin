package main

main :: proc() {
	value: union {int, string} = 1
	_ = (value.(int
	))
}
