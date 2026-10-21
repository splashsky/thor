package main
foo :: proc() {}
main :: proc() {
	t := type_info_of(foo())
	_ = t
}
