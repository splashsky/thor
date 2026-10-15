package main

main :: proc() {
	input: union {int, string} = 1
	switch value in input {case 0..<2: _ = value}
}
