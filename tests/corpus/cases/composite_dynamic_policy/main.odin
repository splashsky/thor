package main

main :: proc() {
	table := map[int]int{1 = 2}
	defer delete(table)
}
