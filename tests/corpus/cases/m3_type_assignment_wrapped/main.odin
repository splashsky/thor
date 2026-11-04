package main

main :: proc() {
	value := 1
	pointer := &value
	first: [^]int = pointer
	second: [^]int = (pointer)
	one: union {int, bool} = value
	two: union {int, bool} = (value)
	_, _, _, _ = first, second, one, two
}
