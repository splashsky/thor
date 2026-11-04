package main

Choice :: enum {First, Last}
Value :: union {Choice, []int}

main :: proc() {
	item: Value
	_ = item == .First
}
