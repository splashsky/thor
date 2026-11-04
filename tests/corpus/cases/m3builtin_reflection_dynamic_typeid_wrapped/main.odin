package main

f :: proc(t: typeid) {
	_ = type_info_of((t))
}

g :: proc($T: typeid, value: T) {
	_ = value
	_ = type_info_of((T))
	_ = typeid_of((T))
}

main :: proc() {
	f(typeid_of((int)))
	g(int, int(1))
}
