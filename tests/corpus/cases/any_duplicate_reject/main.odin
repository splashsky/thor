package main
main :: proc() {
	p: ^int
	q: ^int
	_ = any{ data = p, data = q };
}
