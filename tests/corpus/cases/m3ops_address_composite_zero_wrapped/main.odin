package main

Item :: struct {value: int}

main :: proc() {
	value := (&(Item{1}))
	_ = value
	_ = 1 / 0
}
