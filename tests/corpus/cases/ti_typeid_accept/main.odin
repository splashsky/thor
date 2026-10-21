package main
main :: proc() {
	t := type_info_of(typeid_of(int))
	_ = t
}
