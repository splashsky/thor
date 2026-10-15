package main

Record :: struct {value: int}
maybe :: proc() -> (Record, bool) {return {1}, true}

main :: proc() {
	_ = maybe() or_return.value
}
