package main

main :: proc() {
	input: union {int, string} = 1
	switch in input {case int: return}
}
