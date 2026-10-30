package main
main :: proc() {
	a: [2]string
	b :: [2]string{"a", "b"}
	_ = a + b
}
