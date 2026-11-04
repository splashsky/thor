package main

pair :: proc() -> (int, bool) { return 7, true }
pair_ptr :: proc() -> (int, ^int) { return 7, nil }
optional :: proc() -> (int, bool) #optional_ok { return 7, true }

use_pair :: proc() -> (result: int, status: bool) {
	value := pair() or_return
	return value, true
}

use_pointer :: proc() -> (result: int, status: ^int) {
	value := pair_ptr() or_return
	return value, nil
}

main :: proc() {
	m: map[string]int
	value, ok := m["key"]
	#assert(type_of(value) == int)
	#assert(type_of(ok) == bool)
	x: any = int(7)
	asserted, present := x.(int)
	#assert(type_of(asserted) == int)
	#assert(type_of(present) == bool)
	number, status := pair()
	#assert(type_of(number) == int)
	#assert(type_of(status) == bool)
	optional_value, optional_status := optional()
	#assert(type_of(optional_value) == int)
	#assert(type_of(optional_status) == bool)
	_, _, _, _, _, _, _, _ = value, ok, asserted, present, number, status, optional_value, optional_status
}
