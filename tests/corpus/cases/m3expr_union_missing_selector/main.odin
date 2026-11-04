package main

Item :: union {int, string}

main :: proc() {
	item: Item
	pointer: ^Item
	_ = item.foo
	_ = pointer.foo
}
