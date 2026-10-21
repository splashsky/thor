package main
main :: proc() {
	x: any = nil
	t := type_info_of(x)
	_ = t
	_ = x
}
