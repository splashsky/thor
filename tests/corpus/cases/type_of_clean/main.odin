package main
main :: proc() {
	x := 1;
	n := size_of(type_of(x));
	t := typeid_of(type_of(x));
	_, _ = n, t;
}
