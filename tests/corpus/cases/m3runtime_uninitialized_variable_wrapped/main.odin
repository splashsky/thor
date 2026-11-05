package main

value, other: (int)
items: ([]^(int))

main :: proc() {
	assert((value) == 0 && (other) == 0 && len((items)) == 0)
}
