package main

Record :: struct {value: int}
Records :: #soa[4]Record

main :: proc() {
	a, b: Records
	_ = a == b
}
