package main
value :: 123
outer :: proc() {
	value := 1
	_ = value
	inner :: proc(n: int) -> int {
		if n == 0 {return value}
		return inner(n - 1)
	}
	_ = inner
}
main :: proc() {}
