package main

check :: proc(arg: any, pointer: ^any) {
	value := (arg)
	(value).id = (value.id)
	(value).data = (value.data)
	(pointer).id = (value.id)
	_ = (value)
}
