package main

Items :: distinct []int

main :: proc() {
	items: Items
	pointer: ^Items
	list: [dynamic]int
	table: map[int]int
	fixed: [dynamic; 4]int
	_ = items.foo
	_ = pointer.foo
	_ = list.foo
	_ = table.foo
	_ = fixed.foo
}
