package main

main :: proc() {
	value: int
	_ = value.foo
	_ = ( value ).foo
}
