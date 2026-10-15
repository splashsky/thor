package main

main :: proc() {
	input: union {int, string} = 1
	switch setup := 1; value in input {case int: _ = value; _ = setup}
}
