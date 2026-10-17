package main

identity :: proc(value: $T) -> T {
	return value
}

main :: proc() {
	x := 1
	defer x = 2
	defer identity(3)
	_ = x
}
