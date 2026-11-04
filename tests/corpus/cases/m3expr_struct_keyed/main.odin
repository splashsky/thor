package main
Record :: struct #all_or_none { value: int, ok: bool }
make_record :: proc(value: int, ok: bool) -> Record {
	return Record{ok = ok, value = value}
}
main :: proc() {}
