package main

when true {
	@private
	value: int
}

main :: proc() {
	value = 3
	assert(value == 3)
}
