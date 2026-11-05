package main

import "other"

Value :: distinct int

main :: proc() {
	a: other.Value = 0
	b: Value = (a)
	_ = b
}
