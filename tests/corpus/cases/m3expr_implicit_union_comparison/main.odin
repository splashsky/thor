package main

Choice :: enum {First, Last}
Value :: union {Choice, int}

main :: proc() {
	item: Value = .First
	assert(item == .First)
	assert((.Last) != item)
}
