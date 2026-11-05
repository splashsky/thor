package main

when (false) {
	Item :: struct { value: Missing }
} else {
	Item :: (struct { value: (int) })
}
main :: proc() { item: (Item); (item.value) = 3 }
