package main

Record :: struct {value: int}

main :: proc() {
	item := Record{1}
	fixed := [2]Record{item, item}
	slice := []Record{item, item}
	_, _ = fixed, slice
}
