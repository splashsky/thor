package main
main :: proc() {
	p: ^int
	t: typeid
	_ = any{ foo = p, id = t };
}
