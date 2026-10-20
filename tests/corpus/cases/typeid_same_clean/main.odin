package main
t: typeid
u: typeid
main :: proc() {
	_ = t == t;
	_ = t == u;
}
