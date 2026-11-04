package main
outer :: proc() {
	value := 1
	inner := proc() -> int {return value}
	_ = inner
}
main :: proc() {}
