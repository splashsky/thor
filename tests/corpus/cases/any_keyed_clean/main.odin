package main
main :: proc() {
	p: ^int
	t: typeid
	_ = any{ data = p, id = t };
}
