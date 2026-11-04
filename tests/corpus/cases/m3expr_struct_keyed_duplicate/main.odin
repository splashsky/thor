package main
Record :: struct { value: int, ok: bool }
make_record :: proc(value: int) -> Record {
	return Record{value = value, value = value}
}
main :: proc() {}
