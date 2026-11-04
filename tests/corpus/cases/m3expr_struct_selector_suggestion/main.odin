package main

Item :: struct { apple: int }

main :: proc() {
	item: Item
	pointer: ^Item
	_ = item.aple
	_ = pointer.aple
}
