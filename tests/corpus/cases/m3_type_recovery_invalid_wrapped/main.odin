package main

Bad :: struct {
	value: ^false,
}

bad: Bad

main :: proc() {
	_ = bad.value^
}
