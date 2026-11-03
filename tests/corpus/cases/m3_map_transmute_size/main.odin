package main

main :: proc() {
	values: map[int]int
	words := transmute([4]uintptr)values
	_ = words
}
