package main
main :: proc() {
	a: i32 = 3;
	b: i32 = 5;
	m := min(a, b, 7);
	c: i64 = 9;
	n := min(5, c);
	_, _ = m, n;
}
