package main

query :: proc(value: any, id: typeid) {
	_ = (type_info_of((value.id)))
	_ = (type_info_of((id)))
}

main :: proc() {}
