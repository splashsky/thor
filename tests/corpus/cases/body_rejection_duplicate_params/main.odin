package main
foo :: proc(x, x: int) {
	_ = x;
}
main :: proc() {
	foo(1, 2);
}
