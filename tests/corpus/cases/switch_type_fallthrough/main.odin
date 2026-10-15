package main

main :: proc() {
	input: union {int, string} = 1
	switch value in input {
	case int: _ = value; fallthrough
	case string: _ = value
	}
}
