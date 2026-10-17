package main

identity :: proc "c" (value: $T) -> T {
	return value
}

x := identity(3)

main :: proc() {
	_ = x
}
