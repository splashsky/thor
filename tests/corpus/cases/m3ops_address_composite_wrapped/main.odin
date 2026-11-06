package main

Item :: struct {value: int}

main :: proc() {
	value := 3
	a := &(Item{value})
	b := (&(Item{1}))
	_, _ = a, b
}
