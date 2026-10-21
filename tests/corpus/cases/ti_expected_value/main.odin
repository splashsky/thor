package main
main :: proc() {
	x := 1
	t := type_info_of(x)
	_ = t
	_ = x
}
