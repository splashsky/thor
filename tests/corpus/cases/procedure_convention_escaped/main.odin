package main
increment :: proc "c\x64ecl" (value: int) -> int {
	return value + 1
}
main :: proc() {
	_ = increment(4)
}
