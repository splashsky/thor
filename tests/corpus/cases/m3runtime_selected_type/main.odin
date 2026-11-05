package main

when true {
	Item :: struct { value: int }
} else {
	Item :: struct { value: Missing }
}
main :: proc() { item: Item; item.value = 3 }
