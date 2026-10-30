package main
main :: proc() {
	m := min(3, 1, 2);
	x := max(3, 1, 2);
	s := min("b", "a");
	r := max('a', 'b');
	_, _, _, _ = m, x, s, r;
}
