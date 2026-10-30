package main
main :: proc() {
	Q1 :: min("a", 1);
	z1: int = Q1;
	Q2 :: min(1, "a");
	s2: string = Q2;
	_, _ = z1, s2;
}
