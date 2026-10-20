package main
main :: proc() {
	p: ^int
	_ = any{ p, typeid_of(int) };
}
