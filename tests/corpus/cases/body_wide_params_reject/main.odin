package main
f :: proc(a, b, c, d, e, g, h, i, j: int) {
	_ = a;
}
main :: proc() {
	f(1, 2, 3, 4, 5, 6, 7, 8, "z");
}
