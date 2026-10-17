package main

Value :: union {int, string}

get :: proc() -> ^int {
	return nil
}

get_value :: proc() -> Value {
	return nil
}

main :: proc() {
	_ = get()
	_ = get_value()
}
