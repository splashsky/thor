package main

main :: proc() {
	input: union {int, string} = 1
	switch a, b in input {case int: _ = a; _ = b}
}
