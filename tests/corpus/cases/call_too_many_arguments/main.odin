package main
add :: proc(a, b: int) -> int {
	return a + b;
}
main :: proc() {
	_ = add(1, 2, 3);
}
