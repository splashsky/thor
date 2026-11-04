package main

value: int = 41
next := value + 1

main :: proc() {
	assert(next == 42)
}
