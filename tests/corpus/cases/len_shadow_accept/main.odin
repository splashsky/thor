package main
len :: proc(x: int) -> int {
	return x
}
main :: proc() {
	n := len(1)
	_ = n
}
