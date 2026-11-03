package main

main :: proc() {
	_ = (expand_to_tuple when true else expand_values)([1]int{7})
}
