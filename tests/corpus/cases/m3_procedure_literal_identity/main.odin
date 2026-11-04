package main

first :: proc() {}
second :: proc() {}

main :: proc() {
	assert(first != second)
}
