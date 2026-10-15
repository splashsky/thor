package main

accept :: proc(values: ..int) {}

main :: proc() {
	values := [2]int{1, 2}
	accept(..values[:], ..values[:])
}
