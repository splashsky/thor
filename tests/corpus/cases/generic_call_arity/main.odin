package main

identity :: proc "c" (value: $T) -> T {
	return value
}

x := identity(3, 4)

main :: proc() {
	_ = x
}
