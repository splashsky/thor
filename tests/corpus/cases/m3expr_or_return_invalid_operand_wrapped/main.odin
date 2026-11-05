package main

f :: proc() -> int {
	value: int = ((.Missing) or_return)
	return value
}

main :: proc() {}
