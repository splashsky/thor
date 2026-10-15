package main

main :: proc() {
	values := [2]int{1, 2}
	_ = values[0..<1]
}
