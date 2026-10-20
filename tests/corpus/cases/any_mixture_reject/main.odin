package main
main :: proc() {
	p: ^int
	t: typeid
	_ = any{ p, id = t };
}
