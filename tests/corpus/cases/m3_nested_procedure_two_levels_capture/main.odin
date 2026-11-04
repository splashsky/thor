package main
outer :: proc() {
	value := 1
	_ = value
	first :: proc() {
		second :: proc() -> int {return value}
		_ = second
	}
	_ = first
}
main :: proc() {}
